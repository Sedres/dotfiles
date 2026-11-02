/*
 * niri-window-rec — grabador de UNA ventana para niri.
 *
 * Hace las tres cosas en un solo proceso:
 *   1. D-Bus: org.gnome.Mutter.ScreenCast -> CreateSession / RecordWindow / Start.
 *      niri devuelve el id del nodo de PipeWire en la senal PipeWireStreamAdded
 *      (que niri emite en el OBJETO STREAM, no en la sesion).
 *   2. PipeWire: consume ese nodo como seguidor y saca los fotogramas.
 *   3. ffmpeg: los codifica con h264_vaapi y escribe un .mp4.
 *
 * LAS DOS TRAMPAS MEDIDAS (las dos cuestan un rato si no se saben):
 *
 *  - El id del nodo NO va en "target.object". WirePlumber casa "target.object"
 *    con "object.serial", asi que un id global ahi no encuentra nada y el
 *    gestor de sesiones cae al ORIGEN POR DEFECTO (la webcam), que no ofrece
 *    BGRx: el enlace muere con "no more input formats". El id va como target de
 *    pw_stream_connect, que se convierte en "node.target" y ESE si se casa con
 *    "node.id".
 *
 *  - Hay que pedir el modificador DRM_FORMAT_MOD_LINEAR (0) con
 *    MANDATORY|DONT_FIXATE: niri ofrece dmabufs comprimidos (Y-tiled + CCS) que
 *    no se pueden leer como un plano. Y hay que PUBLICAR EnumFormat con el
 *    tamano como rango (no fixado), o el primer redimensionado mata el enlace.
 *
 * LA CADENCIA LA PONE ESTE PROCESO, NO NIRI. niri empuja fotogramas guiados por
 * dano: una ventana quieta no manda NADA (medido: 1 fotograma en 12 s con una
 * pestana quieta). Alimentar ffmpeg con eso tal cual aceleraria el video —5 s de
 * quietud se quedarian en cero—, asi que un temporizador entrega el ULTIMO
 * fotograma visto a cada tick, haya cambiado o no. Eso da cadencia constante de
 * verdad y ademas absorbe que niri mande mas rapido que --fps.
 *
 * EL TAMANO SE FIJA AL PRIMERO y no cambia: mp4 no admite cambio de resolucion
 * (medido: el `-c copy` de dos tamanos deja el segundo tramo con la resolucion
 * del primero, o sea estirado). Si la ventana crece, se recorta a la caja; si
 * encoge, el resto sale negro. Moverse de sitio o de escritorio no cambia el
 * tamano y niri la sigue solo, que es lo que de verdad importa.
 *
 * SALIDA: silencio por stderr salvo error (lo que escriba se enseña en el panel
 * de la shell). --verbose deja el diagnostico completo, que es lo que se usa
 * para depurar los enlaces de PipeWire.
 *
 * Uso:
 *   niri-window-rec --window <id> --output <fichero.mp4> [opciones]
 *     --fps N              fotogramas por segundo (por defecto 30)
 *     --vaapi-device DEV   dispositivo VAAPI (por defecto, el que se detecte)
 *     --audio DEV          origen de audio Pulse ("@DEFAULT_AUDIO_SINK@.monitor")
 *     --no-audio           sin audio
 *     --bitrate B          bitrate de video (por defecto 12M)
 *     --verbose            diagnostico completo por stderr
 */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <inttypes.h>
#include <errno.h>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <signal.h>
#include <pthread.h>
#include <sys/mman.h>
#include <sys/wait.h>

#include <gio/gio.h>

#include <pipewire/pipewire.h>
#include <spa/param/video/format-utils.h>
#include <spa/param/video/raw.h>
#include <spa/param/buffers.h>
#include <spa/pod/iter.h>
#include <spa/utils/result.h>

#include <drm_fourcc.h>

#define DEST        "org.gnome.Mutter.ScreenCast"
#define ROOT        "/org/gnome/Mutter/ScreenCast"
#define IFACE_ROOT  "org.gnome.Mutter.ScreenCast"
#define IFACE_SESS  "org.gnome.Mutter.ScreenCast.Session"
#define IFACE_STREAM "org.gnome.Mutter.ScreenCast.Stream"

/* Diagnostico solo con --verbose: en marcha normal stderr se queda limpio,
 * porque lo que se escriba ahi acaba tal cual en el panel de la shell. */
static int g_verbose;
#define VLOG(...) do { if (g_verbose) fprintf(stderr, __VA_ARGS__); } while (0)

/* Self-pipe del apagado. Va declarado aqui arriba porque el hilo escritor
 * tambien lo usa para despertar al bucle si ffmpeg se muere (ver writer_main). */
static int g_sigpipe[2];

/* Los fallos SIEMPRE se dicen: son la unica linea que el usuario va a leer. Se
 * marcan con "grabador:" para que se distingan de las de ffmpeg (que heredan
 * nuestro stderr y son el motivo real cuando el que falla es el codificador). */
#define ELOG(...) do { fprintf(stderr, "grabador: " __VA_ARGS__); \
		       fprintf(stderr, "\n"); } while (0)

/* ── opciones ──────────────────────────────────────────────────────────── */
struct opts {
	uint64_t window_id;
	const char *output;
	int fps;
	const char *vaapi;
	const char *audio;      /* NULL = sin audio */
	const char *bitrate;
};

/* ── cola de fotogramas hacia ffmpeg ───────────────────────────────────── */
#define QDEPTH 3
struct qframe {
	void *data;
	size_t len;
};

struct rec {
	/* PipeWire */
	struct pw_main_loop *loop;
	struct pw_loop *pwloop;
	struct pw_stream *stream;
	struct spa_hook stream_listener;
	struct spa_hook core_listener;
	struct spa_source *sig_src;
	struct spa_video_info_raw format;
	int have_format, is_dmabuf, done, fatal;
	unsigned long frames, dropped;
	unsigned long skip_nobuf, skip_nodmabuf, skip_nofd, skip_nostride, skip_nomap;
	int ff_dead;		/* ffmpeg cerro el pipe: no se le puede escribir mas */

	/* canvas fijo (primer tamano visto): en resize se recorta o se rellena */
	unsigned int cw, ch;
	uint8_t *cur;		/* ultimo fotograma ya pasado al canvas */
	size_t cur_len;
	int have_cur;
	pthread_mutex_t cur_lock;
	struct spa_source *timer;
	unsigned long received;	/* fotogramas que manda niri (guiados por dano) */
	unsigned long last_sw, last_sh;

	/* ffmpeg */
	pid_t ffpid;
	int ffstdin;

	/* cola de escritura */
	pthread_t writer;
	pthread_mutex_t qlock;
	pthread_cond_t qcond;
	struct qframe q[QDEPTH];
	int qhead, qtail, qcount, qstop;
	size_t qbytes;

	/* D-Bus */
	struct opts opt;
};

static void die(const char *what)
{
	fprintf(stderr, "grabador: %s: %s\n", what, strerror(errno));
	exit(1);
}

/*
 * Que dispositivo VAAPI usar si no lo dicen. Con DOS tarjetas NO se puede dejar
 * que lo elija ffmpeg: `-init_hw_device vaapi=va` sin ruta coge el primer nodo
 * render (aqui la NVIDIA), que no hace VAAPI, y muere con "Failed to initialise
 * VAAPI connection". Aqui se mira que driver lleva cada /dev/dri/renderD*
 * (DRIVER= en su uevent) y se prefiere el de Intel (i915/xe), que es el que
 * codifica; si no hay ninguno de esos, el primero que no sea nvidia; y si todo
 * falla, NULL y que lo diga ffmpeg.
 */
static const char *pick_vaapi_device(void)
{
	static char best[320];
	DIR *dir;
	struct dirent *e;
	int have_other = 0;

	best[0] = '\0';
	dir = opendir("/dev/dri");
	if (dir == NULL)
		return NULL;
	while ((e = readdir(dir)) != NULL) {
		char uevent[320], line[128];
		FILE *f;
		int is_intel = 0, is_nvidia = 0;

		if (strncmp(e->d_name, "renderD", 7) != 0)
			continue;
		snprintf(uevent, sizeof(uevent), "/sys/class/drm/%s/device/uevent",
			 e->d_name);
		f = fopen(uevent, "r");
		if (f == NULL)
			continue;
		while (fgets(line, sizeof(line), f)) {
			if (strncmp(line, "DRIVER=", 7) != 0)
				continue;
			if (strstr(line, "i915") || strstr(line, "xe"))
				is_intel = 1;
			else if (strstr(line, "nvidia"))
				is_nvidia = 1;
			break;
		}
		fclose(f);
		if (is_intel) {
			snprintf(best, sizeof(best), "/dev/dri/%s", e->d_name);
			break;
		}
		if (!is_nvidia && !have_other) {
			snprintf(best, sizeof(best), "/dev/dri/%s", e->d_name);
			have_other = 1;
		}
	}
	closedir(dir);
	return have_other || best[0] != '\0' ? best : NULL;
}

/* ── ffmpeg ────────────────────────────────────────────────────────────── */
static void ffmpeg_start(struct rec *d)
{
	int pfd[2];
	char size[64], fps[16];
	pid_t pid;
	char *argv[64];
	int n = 0;

	if (pipe(pfd) < 0)
		die("pipe");
	snprintf(size, sizeof(size), "%ux%u", d->cw, d->ch);
	snprintf(fps, sizeof(fps), "%d", d->opt.fps);

	argv[n++] = "ffmpeg";
	argv[n++] = "-hide_banner";
	argv[n++] = "-loglevel"; argv[n++] = "error";
	/* Sin dispositivo detectado no se pasa la opcion: que lo intente ffmpeg
	 * por su cuenta (con una sola tarjeta suele acertar). */
	if (d->opt.vaapi != NULL) {
		argv[n++] = "-vaapi_device"; argv[n++] = (char *)d->opt.vaapi;
	}
	argv[n++] = "-f"; argv[n++] = "rawvideo";
	argv[n++] = "-pix_fmt"; argv[n++] = "bgr0";
	argv[n++] = "-s"; argv[n++] = size;
	argv[n++] = "-r"; argv[n++] = fps;
	argv[n++] = "-i"; argv[n++] = "pipe:0";
	if (d->opt.audio != NULL) {
		argv[n++] = "-f"; argv[n++] = "pulse";
		argv[n++] = "-i"; argv[n++] = (char *)d->opt.audio;
	}
	argv[n++] = "-vf"; argv[n++] = "format=nv12,hwupload";
	argv[n++] = "-c:v"; argv[n++] = "h264_vaapi";
	argv[n++] = "-b:v"; argv[n++] = (char *)d->opt.bitrate;
	argv[n++] = "-bf"; argv[n++] = "0";
	if (d->opt.audio != NULL) {
		argv[n++] = "-c:a"; argv[n++] = "aac";
		argv[n++] = "-b:a"; argv[n++] = "192k";
		argv[n++] = "-shortest";
	}
	argv[n++] = "-movflags"; argv[n++] = "+faststart";
	argv[n++] = "-y";
	argv[n++] = (char *)d->opt.output;
	argv[n++] = NULL;

	pid = fork();
	if (pid < 0)
		die("fork");
	if (pid == 0) {
		dup2(pfd[0], 0);
		close(pfd[0]);
		close(pfd[1]);
		/* silenciar la salida de ffmpeg salvo errores, que van a stderr */
		execvp("ffmpeg", argv);
		_exit(127);
	}
	close(pfd[0]);
	d->ffstdin = pfd[1];
	d->ffpid = pid;
	VLOG("ffmpeg: %ux%u @%dfps -> %s\n", d->cw, d->ch, d->opt.fps, d->opt.output);
}

/* hilo que vacia la cola en el stdin de ffmpeg */
static void *writer_main(void *arg)
{
	struct rec *d = arg;
	for (;;) {
		struct qframe f;
		pthread_mutex_lock(&d->qlock);
		while (d->qcount == 0 && !d->qstop)
			pthread_cond_wait(&d->qcond, &d->qlock);
		if (d->qcount == 0 && d->qstop) {
			pthread_mutex_unlock(&d->qlock);
			break;
		}
		f = d->q[d->qhead];
		d->qhead = (d->qhead + 1) % QDEPTH;
		d->qcount--;
		d->qbytes -= f.len;
		pthread_mutex_unlock(&d->qlock);

		if (f.data != NULL && d->ffstdin >= 0 && !d->ff_dead) {
			size_t off = 0;
			while (off < f.len) {
				ssize_t w = write(d->ffstdin, (char *)f.data + off, f.len - off);
				if (w < 0) {
					if (errno == EINTR)
						continue;
					/* ffmpeg cerro el pipe: su propio
					 * error ya salio por stderr. Se avisa al
					 * bucle por el self-pipe (no se puede
					 * llamar a quit desde otro hilo) para
					 * que la grabacion termine en vez de
					 * quedarse escribiendo a un muerto. */
					d->ff_dead = 1;
					d->fatal = 1;
					unsigned char sig = 0;
					ssize_t r = write(g_sigpipe[1], &sig, 1);
					(void)r;
					break;
				}
				off += w;
			}
		}
		free(f.data);
	}
	return NULL;
}

/* ── PipeWire ──────────────────────────────────────────────────────────── */
static void submit_frame(struct rec *d, const void *p, size_t len)
{
	pthread_mutex_lock(&d->qlock);
	if (d->qcount == QDEPTH) {
		/* el escritor va por detras: se tira el mas viejo, que en una
		 * grabacion de pantalla es lo menos malo */
		struct qframe old = d->q[d->qhead];
		d->qhead = (d->qhead + 1) % QDEPTH;
		d->qcount--;
		d->qbytes -= old.len;
		free(old.data);
		d->dropped++;
	}
	void *copy = malloc(len);
	if (copy == NULL) {
		pthread_mutex_unlock(&d->qlock);
		return;
	}
	memcpy(copy, p, len);
	d->q[d->qtail].data = copy;
	d->q[d->qtail].len = len;
	d->qtail = (d->qtail + 1) % QDEPTH;
	d->qcount++;
	d->qbytes += len;
	pthread_cond_signal(&d->qcond);
	pthread_mutex_unlock(&d->qlock);
}

/* Copia un fotograma al canvas fijo del primer tamano. Se hace a filas: ni se
 * escala ni se copia de mas. Si la ventana encoge, el resto queda negro; si
 * crece, se recorta a lo que cabe. */
static void canvas_frame(struct rec *d, const uint8_t *src, int stride,
			 unsigned int w, unsigned int h)
{
	size_t row = (size_t)d->cw * 4;
	unsigned int y;

	pthread_mutex_lock(&d->cur_lock);
	if (d->cur == NULL) {
		d->cur = malloc(row * d->ch);
		if (d->cur == NULL) {
			pthread_mutex_unlock(&d->cur_lock);
			return;
		}
		d->cur_len = row * d->ch;
	}
	memset(d->cur, 0, d->cur_len);
	for (y = 0; y < h && y < d->ch; y++) {
		unsigned int n = w < d->cw ? w : d->cw;
		memcpy(d->cur + (size_t)y * row, src + (size_t)y * stride, (size_t)n * 4);
	}
	d->have_cur = 1;
	pthread_mutex_unlock(&d->cur_lock);
}

/* niri empuja fotogramas GUIADOS POR DANO: una ventana quieta no manda nada.
 * Alimentar ffmpeg con eso tal cual aceleraria el video (5 s de quietud se
 * quedan en cero). Asi que el ritmo lo pone este temporizador: a cada tick se
 * entrega el ULTIMO fotograma visto, haya cambiado o no. Eso da cadencia
 * constante de verdad y, de paso, absorbe que niri mande mas rapido que fps. */
static void on_timer(void *userdata, uint64_t expirations)
{
	struct rec *d = userdata;
	(void)expirations;
	if (!d->have_cur || d->done)
		return;
	pthread_mutex_lock(&d->cur_lock);
	submit_frame(d, d->cur, d->cur_len);
	pthread_mutex_unlock(&d->cur_lock);
	d->frames++;
}

static void on_process(void *userdata)
{
	struct rec *d = userdata;
	struct pw_buffer *b;
	struct spa_buffer *buf;
	struct spa_data *sd;
	struct spa_chunk *ch;
	uint8_t *p;
	size_t len;

	if (d->done)
		return;
	b = pw_stream_dequeue_buffer(d->stream);
	if (b == NULL) {
		d->skip_nobuf++;
		return;
	}
	buf = b->buffer;
	sd = &buf->datas[0];
	ch = sd->chunk;
	if (!d->is_dmabuf) {
		d->skip_nodmabuf++;
	} else if (sd->fd < 0) {
		d->skip_nofd++;
	} else if (ch->stride == 0) {
		d->skip_nostride++;
	} else {
		len = (size_t)ch->stride * d->format.size.height;
		p = mmap(NULL, len, PROT_READ, MAP_SHARED, sd->fd, 0);
		if (p != MAP_FAILED) {
			canvas_frame(d, p, ch->stride,
				     d->format.size.width, d->format.size.height);
			munmap(p, len);
			d->received++;
			if (d->received == 1)
				VLOG("primer fotograma: %ux%u (canvas %ux%u) stride=%d\n",
				     d->format.size.width, d->format.size.height,
				     d->cw, d->ch, ch->stride);
		} else {
			d->skip_nomap++;
		}
	}
	pw_stream_queue_buffer(d->stream, b);
}

static void on_param_changed(void *userdata, uint32_t id, const struct spa_pod *param)
{
	struct rec *d = userdata;
	uint8_t buffer[1024];
	struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
	const struct spa_pod *params[1];
	struct spa_video_info_raw fmt;

	if (param == NULL || id != SPA_PARAM_Format)
		return;
	if (spa_format_video_raw_parse(param, &fmt) < 0)
		return;
	d->format = fmt;
	d->have_format = 1;
	d->is_dmabuf = spa_pod_find_prop(param, NULL, SPA_FORMAT_VIDEO_modifier) != NULL;
	if (d->cw == 0 || fmt.size.width != d->last_sw || fmt.size.height != d->last_sh)
		VLOG("formato: %ux%u fmt=%d modifier=0x%" PRIx64 " dmabuf=%d\n",
		     fmt.size.width, fmt.size.height, fmt.format,
		     (uint64_t)fmt.modifier, d->is_dmabuf);
	d->last_sw = fmt.size.width;
	d->last_sh = fmt.size.height;

	if (d->cw == 0) {
		d->cw = fmt.size.width;
		d->ch = fmt.size.height;
		if (d->ffpid == 0)
			ffmpeg_start(d);
		/* arranca la cadencia: desde aqui se entrega un fotograma por
		 * tick aunque niri no mande nada nuevo */
		struct timespec tv = {
			.tv_sec = 0,
			.tv_nsec = 1000000000L / (d->opt.fps > 0 ? d->opt.fps : 30),
		};
		d->timer = pw_loop_add_timer(d->pwloop, on_timer, d);
		pw_loop_update_timer(d->pwloop, d->timer, &tv, &tv, false);
	}

	params[0] = spa_pod_builder_add_object(&b,
		SPA_TYPE_OBJECT_ParamBuffers, SPA_PARAM_Buffers,
		SPA_PARAM_BUFFERS_buffers, SPA_POD_CHOICE_RANGE_Int(8, 2, 32),
		SPA_PARAM_BUFFERS_dataType,
			SPA_POD_CHOICE_FLAGS_Int(1 << SPA_DATA_DmaBuf));
	pw_stream_update_params(d->stream, params, 1);
}

static void on_state_changed(void *userdata, enum pw_stream_state old,
			     enum pw_stream_state state, const char *error)
{
	struct rec *d = userdata;
	VLOG("stream: %s -> %s%s%s\n", pw_stream_state_as_string(old),
	     pw_stream_state_as_string(state), error ? " err=" : "",
	     error ? error : "");
	if (state == PW_STREAM_STATE_ERROR) {
		ELOG("el video de la ventana se corto%s%s", error ? ": " : "",
		     error ? error : "");
		d->fatal = 1;
		d->done = 1;
		pw_main_loop_quit(d->loop);
	}
}

static void on_core_error(void *userdata, uint32_t id, int seq, int res, const char *message)
{
	struct rec *d = userdata;
	(void)seq;
	/* res=-32 (EPIPE) con "no more input formats" es la senal de que el
	 * enlace no negocio: casi siempre, que el id no llego como node.target */
	ELOG("PipeWire rechazo el enlace (id=%u res=%d): %s", id, res, message);
	d->fatal = 1;
	/* sin esto el proceso se quedaria esperando hasta el timeout */
	pw_main_loop_quit(d->loop);
}

static const struct pw_stream_events stream_events = {
	PW_VERSION_STREAM_EVENTS,
	.process = on_process,
	.param_changed = on_param_changed,
	.state_changed = on_state_changed,
};
static const struct pw_core_events core_events = {
	PW_VERSION_CORE_EVENTS,
	.error = on_core_error,
};

static const struct spa_pod *build_format(struct spa_pod_builder *b)
{
	struct spa_pod_frame f, fm;
	spa_pod_builder_push_object(b, &f, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat);
	spa_pod_builder_add(b,
		SPA_FORMAT_mediaType, SPA_POD_Id(SPA_MEDIA_TYPE_video),
		SPA_FORMAT_mediaSubtype, SPA_POD_Id(SPA_MEDIA_SUBTYPE_raw),
		SPA_FORMAT_VIDEO_format, SPA_POD_Id(SPA_VIDEO_FORMAT_BGRx),
		0);
	spa_pod_builder_prop(b, SPA_FORMAT_VIDEO_modifier,
		SPA_POD_PROP_FLAG_MANDATORY | SPA_POD_PROP_FLAG_DONT_FIXATE);
	spa_pod_builder_push_choice(b, &fm, SPA_CHOICE_Enum, 0);
	spa_pod_builder_long(b, DRM_FORMAT_MOD_LINEAR);
	spa_pod_builder_long(b, DRM_FORMAT_MOD_LINEAR);
	spa_pod_builder_pop(b, &fm);
	spa_pod_builder_add(b, SPA_FORMAT_VIDEO_size,
		SPA_POD_CHOICE_RANGE_Rectangle(&SPA_RECTANGLE(0, 0),
			&SPA_RECTANGLE(0, 0), &SPA_RECTANGLE(0x7fffffff, 0x7fffffff)),
		0);
	return spa_pod_builder_pop(b, &f);
}

/* El apagado no se apoya en pw_loop_add_signal (signalfd): a veces la senal
 * se quedaba sin atender. Un self-pipe no tiene ese problema — el manejador
 * solo escribe un byte (seguro en contexto de senal) y el bucle se entera por
 * un source de E/S normal. */
static int g_sigpipe[2] = { -1, -1 };

static void sig_handler(int signum){
	unsigned char c = (unsigned char)signum;
	ssize_t r = write(g_sigpipe[1], &c, 1);
	(void)r;
}

static void on_sig_io(void *userdata, int fd, uint32_t mask)
{
	struct rec *d = userdata;
	unsigned char c;
	if (!(mask & SPA_IO_IN))
		return;
	while (read(fd, &c, 1) == 1)
		;
	d->done = 1;
	pw_main_loop_quit(d->loop);
}

/* ── D-Bus: crea la sesion y devuelve el id del nodo ───────────────────── */
struct dbus_wait {
	uint64_t node;
	int closed;		/* niri cerro la sesion: la ventana no vale */
	GMainLoop *ml;
};

static void on_stream_signal(GDBusConnection *conn, const gchar *sender,
	const gchar *path, const gchar *iface, const gchar *signal,
	GVariant *params, gpointer user_data)
{
	(void)conn; (void)sender; (void)path; (void)iface;
	struct dbus_wait *w = user_data;
	if (g_strcmp0(signal, "PipeWireStreamAdded") == 0 && params != NULL) {
		GVariant *v = g_variant_get_child_value(params, 0);
		w->node = g_variant_get_uint32(v);
		g_variant_unref(v);
		g_main_loop_quit(w->ml);
	}
}

/* Con una ventana que no existe (o que se cerro entre el clic y el arranque)
 * niri no falla en RecordWindow: cierra la sesion. Sin escuchar esto habria que
 * esperar los 10 s del timeout para decir tonteria. */
static void on_session_closed(GDBusConnection *conn, const gchar *sender,
	const gchar *path, const gchar *iface, const gchar *signal,
	GVariant *params, gpointer user_data)
{
	(void)conn; (void)sender; (void)path; (void)iface; (void)signal; (void)params;
	struct dbus_wait *w = user_data;
	if (w->node == 0) {
		w->closed = 1;
		g_main_loop_quit(w->ml);
	}
}

static gboolean quit_loop_cb(gpointer user_data)
{
	g_main_loop_quit(user_data);
	return G_SOURCE_REMOVE;
}

static int dbus_make_session(const struct opts *opt, uint64_t *node_out)
{
	GError *err = NULL;
	GDBusConnection *bus;
	GVariantBuilder b;
	GVariant *r;
	gchar *sess = NULL, *stream = NULL;
	GMainLoop *ml;
	guint timeout_id, sig_id, closed_id;
	struct dbus_wait wait = { 0 };

	bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &err);
	if (bus == NULL) {
		ELOG("no se pudo hablar con niri: %s", err->message);
		return -1;
	}

	g_variant_builder_init(&b, G_VARIANT_TYPE("a{sv}"));
	r = g_dbus_connection_call_sync(bus, DEST, ROOT, IFACE_ROOT, "CreateSession",
		g_variant_new("(a{sv})", &b), G_VARIANT_TYPE("(o)"),
		G_DBUS_CALL_FLAGS_NONE, -1, NULL, &err);
	if (r == NULL) {
		ELOG("niri no abrio la sesion de captura: %s", err->message);
		return -1;
	}
	g_variant_get(r, "(o)", &sess);
	g_variant_unref(r);

	g_variant_builder_init(&b, G_VARIANT_TYPE("a{sv}"));
	g_variant_builder_add(&b, "{sv}", "window-id", g_variant_new_uint64(opt->window_id));
	r = g_dbus_connection_call_sync(bus, DEST, sess, IFACE_SESS, "RecordWindow",
		g_variant_new("(a{sv})", &b), G_VARIANT_TYPE("(o)"),
		G_DBUS_CALL_FLAGS_NONE, -1, NULL, &err);
	if (r == NULL) {
		ELOG("esa ventana ya no se puede grabar (id %" PRIu64 "): %s",
		     opt->window_id, err->message);
		return -1;
	}
	g_variant_get(r, "(o)", &stream);
	g_variant_unref(r);

	/* El bucle tiene que existir ANTES de suscribirse: la senal puede
	 * entregarse ya durante el Start, y el callback la necesita. */
	ml = g_main_loop_new(NULL, FALSE);
	wait.ml = ml;

	sig_id = g_dbus_connection_signal_subscribe(bus, DEST, IFACE_STREAM,
		"PipeWireStreamAdded", stream, NULL, G_DBUS_SIGNAL_FLAGS_NONE,
		on_stream_signal, &wait, NULL);
	closed_id = g_dbus_connection_signal_subscribe(bus, DEST, IFACE_SESS,
		"Closed", sess, NULL, G_DBUS_SIGNAL_FLAGS_NONE,
		on_session_closed, &wait, NULL);

	r = g_dbus_connection_call_sync(bus, DEST, sess, IFACE_SESS, "Start",
		NULL, NULL, G_DBUS_CALL_FLAGS_NONE, -1, NULL, &err);
	if (r == NULL) {
		ELOG("niri no arranco la captura: %s", err->message);
		return -1;
	}
	g_variant_unref(r);

	timeout_id = g_timeout_add_seconds(10, quit_loop_cb, ml);
	g_main_loop_run(ml);
	if (wait.node != 0)
		g_source_remove(timeout_id);
	g_main_loop_unref(ml);
	g_dbus_connection_signal_unsubscribe(bus, sig_id);
	g_dbus_connection_signal_unsubscribe(bus, closed_id);

	if (wait.node == 0) {
		if (wait.closed)
			ELOG("esa ventana ya no esta abierta");
		else
			ELOG("niri no entrego el video de la ventana (10 s sin nodo)");
		return -1;
	}
	VLOG("sesion=%s stream=%s nodo=%" PRIu64 "\n", sess, stream, wait.node);
	*node_out = wait.node;
	return 0;
}

int main(int argc, char *argv[])
{
	struct rec d;
	uint64_t node = 0;
	struct pw_loop *loop;
	struct pw_context *ctx;
	struct pw_core *core;
	struct pw_properties *props;
	uint8_t buffer[8192];
	struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
	const struct spa_pod *params[1];
	int rc, i, status;

	pw_init(&argc, &argv);
	/* si ffmpeg muere, el write del hilo escritor devuelve EPIPE en vez de
	 * matarnos con SIGPIPE */
	signal(SIGPIPE, SIG_IGN);
	memset(&d, 0, sizeof(d));
	d.ffstdin = -1;
	d.opt.fps = 30;
	d.opt.bitrate = "12M";
	/* La deteccion va aqui y no en ffmpeg_start para que --verbose la pueda
	 * contar antes de que ffmpeg arranque. */
	d.opt.vaapi = pick_vaapi_device();
	d.opt.audio = "@DEFAULT_AUDIO_SINK@.monitor";

	for (i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--window") && i + 1 < argc)
			d.opt.window_id = strtoull(argv[++i], NULL, 0);
		else if (!strcmp(argv[i], "--output") && i + 1 < argc)
			d.opt.output = argv[++i];
		else if (!strcmp(argv[i], "--fps") && i + 1 < argc)
			d.opt.fps = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--vaapi-device") && i + 1 < argc)
			d.opt.vaapi = argv[++i];
		else if (!strcmp(argv[i], "--audio") && i + 1 < argc)
			d.opt.audio = argv[++i];
		else if (!strcmp(argv[i], "--no-audio"))
			d.opt.audio = NULL;
		else if (!strcmp(argv[i], "--bitrate") && i + 1 < argc)
			d.opt.bitrate = argv[++i];
		else if (!strcmp(argv[i], "--verbose"))
			g_verbose = 1;
		else {
			ELOG("opcion desconocida '%s'", argv[i]);
			return 2;
		}
	}
	if (d.opt.window_id == 0 || d.opt.output == NULL) {
		fprintf(stderr, "uso: %s --window <id> --output <f.mp4> "
			"[--fps N] [--vaapi-device DEV] [--audio DEV|--no-audio] "
			"[--bitrate B] [--verbose]\n", argv[0]);
		return 2;
	}
	VLOG("vaapi: %s\n", d.opt.vaapi ? d.opt.vaapi : "(sin detectar)");

	if (dbus_make_session(&d.opt, &node) < 0)
		return 1;

	pthread_mutex_init(&d.qlock, NULL);
	pthread_mutex_init(&d.cur_lock, NULL);
	pthread_cond_init(&d.qcond, NULL);
	d.loop = pw_main_loop_new(NULL);
	if (d.loop == NULL)
		die("pw_main_loop_new");
	loop = pw_main_loop_get_loop(d.loop);
	d.pwloop = loop;
	ctx = pw_context_new(loop, NULL, 0);
	if (ctx == NULL)
		die("pw_context_new");
	core = pw_context_connect(ctx, NULL, 0);
	if (core == NULL)
		die("pw_context_connect");
	pw_core_add_listener(core, &d.core_listener, &core_events, &d);

	props = pw_properties_new(PW_KEY_MEDIA_TYPE, "Video",
		PW_KEY_MEDIA_CATEGORY, "Capture", NULL);
	d.stream = pw_stream_new(core, "niri-window-rec", props);
	pw_stream_add_listener(d.stream, &d.stream_listener, &stream_events, &d);

	if (pipe(g_sigpipe) < 0)
		die("pipe(signal)");
	fcntl(g_sigpipe[0], F_SETFL, O_NONBLOCK);
	fcntl(g_sigpipe[1], F_SETFL, O_NONBLOCK);
	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = sig_handler;
	sigemptyset(&sa.sa_mask);
	sa.sa_flags = SA_RESTART;
	sigaction(SIGINT, &sa, NULL);
	sigaction(SIGTERM, &sa, NULL);

	d.sig_src = pw_loop_add_io(loop, g_sigpipe[0], SPA_IO_IN, false, on_sig_io, &d);

	params[0] = build_format(&b);
	/* OJO: el id global va como target de connect (node.target), nunca en
	 * target.object (WirePlumber casa target.object con object.serial). */
	rc = pw_stream_connect(d.stream, PW_DIRECTION_INPUT, (uint32_t)node,
		PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_RT_PROCESS,
		params, 1);
	if (rc < 0) {
		ELOG("no se pudo enlazar con el video de la ventana: %s",
		     strerror(-rc));
		return 1;
	}

	pthread_create(&d.writer, NULL, writer_main, &d);

	pw_main_loop_run(d.loop);

	/* Cierre ordenado: se cierra el stdin de ffmpeg (EOF) y se le espera,
	 * que es lo que remata el .mp4 con su cabecera. */
	d.qstop = 1;
	pthread_mutex_lock(&d.qlock);
	pthread_cond_signal(&d.qcond);
	pthread_mutex_unlock(&d.qlock);
	pthread_join(d.writer, NULL);
	if (d.ffstdin >= 0)
		close(d.ffstdin);
	if (d.ffpid > 0) {
		waitpid(d.ffpid, &status, 0);
		VLOG("ffmpeg salio con %d\n",
		     WIFEXITED(status) ? WEXITSTATUS(status) : -1);
		/* Un ffmpeg que no sale con 0 deja el .mp4 a medias (sin su
		 * moov), asi que cuenta como fallo aunque hayan salido fotogramas.
		 * No se imprime nada: el error de verdad ya lo escribio el. */
		if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
			d.fatal = 1;
	}
	VLOG("total: entregados=%lu (de niri=%lu) descartados=%lu (nobuf=%lu nodma=%lu nofd=%lu nostride=%lu nomap=%lu)\n",
	     d.frames, d.received, d.dropped, d.skip_nobuf, d.skip_nodmabuf,
	     d.skip_nofd, d.skip_nostride, d.skip_nomap);

	free(d.cur);
	pw_stream_destroy(d.stream);
	pw_context_destroy(ctx);
	pw_main_loop_destroy(d.loop);
	pthread_mutex_destroy(&d.qlock);
	pthread_cond_destroy(&d.qcond);
	pw_deinit();

	/* Cualquier fallo cuenta como grabacion fallida, aunque hayan salido
	 * fotogramas: un .mp4 cortado no es una grabacion buena. */
	return d.fatal ? 1 : 0;
}

// bluenight — filtro anti luz azul por rampas gamma REALES.
// Usa el protocolo wlr-gamma-control-unstable-v1 (el de gammastep/wlsunset),
// soportado por niri: se ajustan las rampas gamma de cada salida para rebajar
// la luz azul (los negros siguen negros; no es un tinte encima).
//
//   bluenight <kelvin>          una pasada: aplica la rampa y sale. Útil en
//                               compositores que conservan la rampa al
//                               desconectar el cliente (wlroots).
//   bluenight daemon <kelvin>   MODO PRINCIPAL: aplica la rampa y se queda
//                               vivo con la conexión abierta. En niri la rampa
//                               se resetea en cuanto el cliente que la puso
//                               sale, así que hace falta quedarse conectado
//                               (igual que gammastep/wlsunset). Para apagar,
//                               matar el proceso (SIGTERM/SIGINT): el
//                               compositor suelta la rampa y vuelve al color
//                               normal por sí solo.
//   bluenight off               restaura la rampa identidad y sale.
//
//   bluenight <kelvin> acepta 1000..10000 K; 6500 K = sin filtro.
//
// Nota sobre niri: solo puede haber UN cliente con control gamma por salida a
// la vez; un cliente nuevo recibe el evento `failed` mientras otro tenga el
// control. Por eso el wrapper (bluenight.sh) mata el daemon anterior antes de
// lanzar uno nuevo.
//
// Mismo algoritmo de temperatura que wlsunset (Tanner Helland).
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/mman.h>
#include <wayland-client.h>
#include "gamma-control-protocol.h"

static struct zwlr_gamma_control_manager_v1 *manager = NULL;

#define MAX_OUTPUTS 8
struct output_t {
  struct wl_output *wl_output;
  struct zwlr_gamma_control_v1 *control;
  uint32_t size;
  int got_size;
  int failed;
};
static struct output_t outputs[MAX_OUTPUTS];
static int noutputs = 0;

// Fds de las rampas: NO se pueden cerrar hasta que la solicitud set_gamma se
// haya enviado de verdad (wl_display_flush); cerrarlos antes provoca EBADF en
// el sendmsg y la rampa nunca llega al compositor. En modo daemon se quedan
// abiertos (como wlsunset) y se cierran al salir.
static int ramp_fds[MAX_OUTPUTS];
static int n_ramp_fds = 0;

// Los parámetros sin usar de los callbacks del protocolo no se pueden quitar:
// la firma la fija el .c generado por wayland-scanner. Se marcan con
// `(void)param;` para que el warning se calle y quede claro que es a propósito,
// no un descuido.
static void control_size(void *data, struct zwlr_gamma_control_v1 *c, uint32_t size) {
  (void)data;
  for (int i = 0; i < noutputs; i++)
    if (outputs[i].control == c) { outputs[i].size = size; outputs[i].got_size = 1; return; }
}
static void control_failed(void *data, struct zwlr_gamma_control_v1 *c) {
  (void)data;
  for (int i = 0; i < noutputs; i++)
    if (outputs[i].control == c) { outputs[i].failed = 1; outputs[i].got_size = 1; return; }
}
static const struct zwlr_gamma_control_v1_listener control_listener = {
  .gamma_size = control_size,
  .failed = control_failed,
};

static void registry_global(void *data, struct wl_registry *reg, uint32_t name,
                            const char *iface, uint32_t version) {
  (void)data; (void)version;
  if (strcmp(iface, wl_output_interface.name) == 0) {
    if (noutputs < MAX_OUTPUTS)
      outputs[noutputs++].wl_output =
        wl_registry_bind(reg, name, &wl_output_interface, 1);
  } else if (strcmp(iface, zwlr_gamma_control_manager_v1_interface.name) == 0) {
    manager = wl_registry_bind(reg, name,
      &zwlr_gamma_control_manager_v1_interface, 1);
  }
}
static void registry_remove(void *data, struct wl_registry *reg, uint32_t name) {
  (void)data; (void)reg; (void)name;
}
static const struct wl_registry_listener registry_listener = {
  .global = registry_global,
  .global_remove = registry_remove,
};

// Temperatura de color (K) → factores por canal RGB [0..1] (Tanner Helland).
static void temperature_factors(double kelvin, double *rf, double *gf, double *bf) {
  double t = kelvin / 100.0, r, g, b;
  if (t <= 66.0) {
    r = 255.0;
    g = 99.4708025861 * log(t) - 161.1195681661;
    b = t <= 19.0 ? 0.0 : 138.5177312231 * log(t - 10.0) - 305.0447927307;
  } else {
    r = 329.698727446 * pow(t - 60.0, -0.1332047592);
    g = 288.1221695283 * pow(t - 60.0, -0.0755148492);
    b = 255.0;
  }
  // Cada `if` en su línea: con dos por línea, gcc avisa de "misleading
  // indentation" porque el segundo parece estar dentro del primero. El
  // comportamiento es el mismo (no hay llaves de por medio), pero leerlos juntos
  // invita a pensar que el segundo solo corre dentro del primero.
  if (r < 0) r = 0;
  if (r > 255) r = 255;
  if (g < 0) g = 0;
  if (g > 255) g = 255;
  if (b < 0) b = 0;
  if (b > 255) b = 255;
  *rf = r / 255.0; *gf = g / 255.0; *bf = b / 255.0;
}

// Espera eventos del display hasta `ms` milisegundos (indefinidamente si
// ms <= 0, para el modo daemon). Devuelve 0 si todo bien, -1 si hubo error.
static int wait_events(struct wl_display *d, int ms) {
  struct pollfd fds = { .fd = wl_display_get_fd(d), .events = POLLIN };
  for (;;) {
    while (wl_display_prepare_read(d) != 0 && wl_display_dispatch_pending(d) != -1) {}
    if (wl_display_flush(d) < 0 && errno != EAGAIN) return -1;
    struct timespec ts;
    if (ms > 0) { ts.tv_sec = ms / 1000; ts.tv_nsec = (long)(ms % 1000) * 1000000L; }
    int p = ppoll(&fds, 1, ms > 0 ? &ts : NULL, NULL);
    if (p < 0) { if (errno == EINTR) continue; return -1; }
    if (p > 0) wl_display_read_events(d);
    wl_display_dispatch_pending(d);
    if (wl_display_get_error(d)) return -1;
    if (ms > 0) {
      ms -= 20;
      if (ms <= 0) return 0;
    }
  }
}

// Pide control gamma y espera los tamaños de rampa de cada salida.
static int request_gamma_controls(struct wl_display *d) {
  for (int i = 0; i < noutputs; i++) {
    outputs[i].control = zwlr_gamma_control_manager_v1_get_gamma_control(
      manager, outputs[i].wl_output);
    zwlr_gamma_control_v1_add_listener(outputs[i].control, &control_listener, NULL);
  }

  int all = 0;
  for (int tries = 0; tries < 12 && !all; tries++) {
    all = 1;
    for (int i = 0; i < noutputs; i++)
      if (!outputs[i].got_size) { all = 0; break; }
    if (!all) wait_events(d, 60);
  }

  int n = 0;
  for (int i = 0; i < noutputs; i++)
    if (outputs[i].got_size && !outputs[i].failed) n++;
  return n;
}

// Crea la rampa y la asocia a cada salida.
// FORMATO IMPORTANTE: el protocolo (y niri) espera las tres rampas
// CONCATENADAS — primero la rampa roja completa (size valores), luego la
// verde, luego la azul — NO intercaladas [R,G,B,R,G,B,...] (eso es lo que
// produce el aspecto "pantalla rota" en niri). wlroots hace lo mismo
// (r = table; g = table + ramp_size; b = table + 2 * ramp_size).
static void prepare_ramps(int off, double kelvin) {
  double rf, gf, bf;
  if (off) { rf = gf = bf = 1.0; }
  else { temperature_factors(kelvin, &rf, &gf, &bf); }

  for (int i = 0; i < noutputs; i++) {
    if (outputs[i].failed || !outputs[i].got_size) continue;
    uint32_t sz = outputs[i].size;
    size_t nbytes = (size_t)sz * 3 * 2;
    int fd = memfd_create("bluenight-gamma", 0);
    if (fd < 0) continue;
    if (ftruncate(fd, (off_t)nbytes) != 0) { close(fd); continue; }
    uint16_t *ramp = mmap(NULL, nbytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (ramp == MAP_FAILED) { close(fd); continue; }

    for (uint32_t n = 0; n < sz; n++) {
      double v = sz > 1 ? (double)n / (sz - 1) : 1.0;
      ramp[n]        = (uint16_t)(65535.0 * v * rf);      // rampa roja
      ramp[sz + n]   = (uint16_t)(65535.0 * v * gf);      // rampa verde
      ramp[2*sz + n] = (uint16_t)(65535.0 * v * bf);      // rampa azul
    }
    munmap(ramp, nbytes);
    zwlr_gamma_control_v1_set_gamma(outputs[i].control, fd, sz);
    if (n_ramp_fds < MAX_OUTPUTS) ramp_fds[n_ramp_fds++] = fd;
  }
}

int main(int argc, char **argv) {
  int daemon = 0, off = 0;
  double kelvin = 0;
  if (argc >= 3 && strcmp(argv[1], "daemon") == 0) {
    daemon = 1;
    kelvin = atof(argv[2]);
  } else if (argc >= 2) {
    off = strcmp(argv[1], "off") == 0;
    if (!off) kelvin = atof(argv[1]);
  } else {
    fprintf(stderr, "uso: bluenight [daemon] <kelvin> | off\n");
    return 1;
  }
  // Rango 1000..10000 K. El `isfinite` no es decorativo: sin él, atof("nan")
  // pasa el rango, porque en IEEE-754 un NaN no es mayor ni menor que nada
  // (las dos comparaciones dan falso), y el NaN llega hasta temperature_factors()
  // y hasta la rampa que se manda al compositor. NightLight le pasa un entero
  // ya redondeado, pero el binario también se llama a mano.
  if (!off && (!isfinite(kelvin) || kelvin < 1000.0 || kelvin > 10000.0)) {
    fprintf(stderr, "temperatura fuera de rango\n");
    return 1;
  }
  signal(SIGPIPE, SIG_IGN);

  struct wl_display *d = wl_display_connect(NULL);
  if (!d) { fprintf(stderr, "no se pudo conectar a Wayland\n"); return 2; }

  struct wl_registry *reg = wl_display_get_registry(d);
  wl_registry_add_listener(reg, &registry_listener, NULL);
  wl_display_roundtrip(d);
  wl_registry_destroy(reg);

  if (noutputs == 0) { fprintf(stderr, "sin salidas\n"); return 3; }
  if (!manager) {
    fprintf(stderr, "el compositor no soporta wlr-gamma-control\n");
    return 4;
  }

  int ok = request_gamma_controls(d);
  prepare_ramps(off, kelvin);
  // El flush envía las solicitudes (con sus fds); solo ahora se puede liberar
  // la memoria de los fds que ya no haga falta mantener.
  wl_display_flush(d);
  fprintf(stderr, "bluenight: %d/%d salidas\n", ok, noutputs);

  if (daemon && ok > 0) {
    // La rampa queda aplicada mientras vivamos. Al morir (SIGTERM/SIGINT/kill)
    // el compositor restaura el color normal por sí solo.
    while (wait_events(d, -1) == 0) {}
    // Limpieza normal al salir por error de conexión, no por kill.
    for (int i = 0; i < n_ramp_fds; i++) close(ramp_fds[i]);
    for (int i = 0; i < noutputs; i++) {
      if (outputs[i].control) zwlr_gamma_control_v1_destroy(outputs[i].control);
      if (outputs[i].wl_output) wl_output_destroy(outputs[i].wl_output);
    }
    if (manager) zwlr_gamma_control_manager_v1_destroy(manager);
    wl_display_disconnect(d);
    return 0;
  }

  // one-shot / off: cerrar fds tras el flush y salir.
  for (int i = 0; i < n_ramp_fds; i++) close(ramp_fds[i]);
  for (int i = 0; i < noutputs; i++) {
    if (outputs[i].control) zwlr_gamma_control_v1_destroy(outputs[i].control);
    if (outputs[i].wl_output) wl_output_destroy(outputs[i].wl_output);
  }
  if (manager) zwlr_gamma_control_manager_v1_destroy(manager);
  wl_display_disconnect(d);
  return ok > 0 ? 0 : (off ? 0 : 5);
}
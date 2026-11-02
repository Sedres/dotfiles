#!/bin/sh
# CPU: delta between two samples 200ms apart
s1=$(awk '/^cpu / {print $2+$3+$4+$5+$6+$7+$8, $5; exit}' /proc/stat)
sleep 0.2
s2=$(awk '/^cpu / {print $2+$3+$4+$5+$6+$7+$8, $5; exit}' /proc/stat)
cpu=$(awk -v a="$s1" -v b="$s2" 'BEGIN { split(a,x," "); split(b,y," "); dt=y[1]-x[1]; di=y[2]-x[2]; if (dt>0) print int((dt-di)*100/dt); else print 0 }')

# CPU temp (package)
cputemp=$(sensors 2>/dev/null | awk '/Package id 0:/ {gsub(/[^0-9.]/,"",$4); print $4; exit}')
[ -z "$cputemp" ] && cputemp=0

# CPU freq (MHz)
cpufreq=$(awk '/^cpu MHz/ {printf "%.0f", $4; exit}' /proc/cpuinfo)
[ -z "$cpufreq" ] && cpufreq=0

# CPU cores
cpucores=$(nproc 2>/dev/null)
[ -z "$cpucores" ] && cpucores=1

# CPU model
cpumodel=$(awk -F: '/^model name/ {gsub(/^ +/,"",$2); print $2; exit}' /proc/cpuinfo)

# RAM (KB)
memtotal=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
memavail=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
memused=$((memtotal - memavail))

# Disk root (bytes)
disktotal=$(df -B1 / | awk 'NR==2 {print $2}')
diskused=$(df -B1 / | awk 'NR==2 {print $3}')
diskname=$(df / | awk 'NR==2 {print $1}' | sed 's|/dev/||')

# GPU (NVIDIA)
gpuinfo=$(nvidia-smi --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv,noheader 2>/dev/null | head -1)
gpuname=$(echo "$gpuinfo" | cut -d, -f1 | sed 's/^ *//;s/ *$//')
gputemp=$(echo "$gpuinfo" | cut -d, -f2 | tr -d ' °C')
gpuusage=$(echo "$gpuinfo" | cut -d, -f3 | tr -d ' %')
gpuvramused=$(echo "$gpuinfo" | cut -d, -f4 | awk '{print $1}')
gpuvramtotal=$(echo "$gpuinfo" | cut -d, -f5 | awk '{print $1}')

# Load average (1 min)
loadavg=$(awk '{print $1}' /proc/loadavg)

# Uptime (seconds)
uptime=$(awk '{printf "%.0f", $1}' /proc/uptime)

echo "CPU $cpu"
echo "CPU_TEMP $cputemp"
echo "CPU_FREQ $cpufreq"
echo "CPU_CORES $cpucores"
echo "CPU_MODEL $cpumodel"
echo "RAM_USED $memused"
echo "RAM_TOTAL $memtotal"
echo "DISK_USED $diskused"
echo "DISK_TOTAL $disktotal"
echo "DISK_NAME $diskname"
echo "GPU_NAME $gpuname"
echo "GPU_TEMP $gputemp"
echo "GPU_USAGE $gpuusage"
echo "GPU_VRAM_USED $gpuvramused"
echo "GPU_VRAM_TOTAL $gpuvramtotal"
echo "LOAD $loadavg"
echo "UPTIME $uptime"

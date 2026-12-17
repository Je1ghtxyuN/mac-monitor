// clang -O2 Tools/Benchmark.c -o build/benchmark && build/benchmark PID SECONDS
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/resource.h>

static struct rusage_info_v4 usage(int pid) {
    struct rusage_info_v4 r;
    if (proc_pid_rusage(pid,RUSAGE_INFO_V4,(rusage_info_t *)&r)) { perror("proc_pid_rusage"); exit(1); }
    return r;
}
int main(int argc,char **argv) {
    if(argc!=3 || atoi(argv[2])<1) return 2;
    int pid=atoi(argv[1]),seconds=atoi(argv[2]);
    mach_timebase_info_data_t scale;
    mach_timebase_info(&scale);
    struct rusage_info_v4 a=usage(pid),b=a;
    uint64_t start=mach_absolute_time();
    double rss=0,footprint=0;
    for(int i=0;i<seconds;i++){
        sleep(1);
        b=usage(pid);
        if(a.ri_proc_start_abstime!=b.ri_proc_start_abstime) return 3;
        rss+=b.ri_resident_size;
        footprint+=b.ri_phys_footprint;
    }
    double elapsed=mach_absolute_time()-start;
    double parent=b.ri_user_time+b.ri_system_time-a.ri_user_time-a.ri_system_time;
    double child=b.ri_child_user_time+b.ri_child_system_time-a.ri_child_user_time-a.ri_child_system_time;
    printf("%.2fs main=%.3f%% child=%.3f%% total=%.3f%% mean RSS=%.2f MiB mean footprint=%.2f MiB\n",
        elapsed*scale.numer/scale.denom/1e9,100*parent/elapsed,100*child/elapsed,100*(parent+child)/elapsed,rss/seconds/1048576,footprint/seconds/1048576);
}

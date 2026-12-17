#include "Hardware.h"
#include <mach/mach.h>
#include <IOKit/IOKitLib.h>
#include <string.h>
#include <arpa/inet.h>

int readLoads(double *loads, int limit) {
    static uint32_t last[128][CPU_STATE_MAX];
    static int previous;
    processor_info_array_t ticks;
    natural_t n;
    mach_msg_type_number_t count;
    host_t host=mach_host_self();
    kern_return_t status=host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &n, &ticks, &count);
    mach_port_deallocate(mach_task_self(),host);
    if (status) return 0;
    int size = n < limit ? n : limit;
    if (size > 128) size = 128;
    for(int i=0;i<size;i++){
        double total=0, idle=0;
        for(int j=0;j<CPU_STATE_MAX;j++){
            uint32_t value=ticks[i*CPU_STATE_MAX+j], delta=value-last[i][j];
            last[i][j]=value;
            total+=delta;
            if(j==CPU_STATE_IDLE) idle=delta;
        }
        loads[i]=total ? 100*(total-idle)/total : 0;
    }
    vm_deallocate(mach_task_self(), (vm_address_t)ticks, count*sizeof(*ticks));
    int ready=previous==size;
    previous=size;
    return ready ? size : 0;
}


// AppleSMC user client ABI. Read-only index (8), metadata (9) and value (5) requests.
typedef struct {
    uint32_t key;
    uint8_t version[6];
    struct {uint16_t version,length; uint32_t cpu,gpu,mem;} limits;
    struct {uint32_t size,type; uint8_t flags;} info;
    uint8_t result,status,cmd;
    uint32_t index;
    uint8_t data[32];
} Message;
_Static_assert(sizeof(Message)==80,"SMC layout");

static int request(io_connect_t port, Message *in, Message *out){
    size_t len=sizeof(*out);
    return IOConnectCallStructMethod(port,2,in,sizeof(*in),out,&len)==0 && len==sizeof(*out) && !out->result;
}


static io_connect_t smc;
static int connectSMC(void) {
    if (smc) return 1;
    io_service_t svc=IOServiceGetMatchingService(0,IOServiceMatching("AppleSMC"));
    if(!svc) return 0;
    kern_return_t err=IOServiceOpen(svc,mach_task_self(),0,&smc);
    IOObjectRelease(svc);
    return err==KERN_SUCCESS;
}

// Metadata belongs to this connection. Only accessed by the serial sampler.
typedef struct { uint32_t key, size, type; } Format;
static Format formats[512];
static int readKey(uint32_t key, Message *out, uint32_t *type) {
    if(!connectSMC()) return 0;
    Format *entry=&formats[(key^(key>>8)^(key>>16))%512];
    Message in={.key=key,.cmd=9};
    if(entry->key!=key){
        if(!request(smc,&in,out)||!out->info.size||out->info.size>32) return 0;
        *entry=(Format){key,out->info.size,out->info.type};
    }
    *type=entry->type;
    in.info.size=entry->size;
    in.cmd=5;
    if(request(smc,&in,out)) return (int)entry->size;
    entry->key=0;
    return 0;
}

float sensor(const char *key){
    if(!key || strlen(key)!=4) return -1;
    uint32_t code=0,type=0;
    for(int i=0;i<4;i++) code=(code<<8)|(unsigned char)key[i];
    Message out={0};
    int size=readKey(code,&out,&type);
    if(size==4 && type=='flt '){
        float f;
        memcpy(&f,out.data,4);
        return f;
    }
    uint16_t v=((uint16_t)out.data[0]<<8)|out.data[1];
    if(size==2 && type=='sp78') return (int16_t)v/256.0f;
    if(size==2 && type=='fpe2') return v/4.0f;
    if(size==2 && type=='ui16') return v;
    if(size==1 && type=='ui8 ') return out.data[0];
    return -1;
}

int discoverSensors(uint32_t *keys,int capacity) {
    Message out={0};
    uint32_t type;
    if(readKey('#KEY',&out,&type)!=4) return 0;
    uint32_t count=0;
    memcpy(&count,out.data,4);
    count=ntohl(count);
    if(count>65536) return 0;
    int found=0;
    for(uint32_t i=0;i<count && found<capacity;i++){
        Message in={.cmd=8,.index=i};
        if(!request(smc,&in,&out)) continue;
        if((out.key>>24)=='T' || (out.key>>24)=='F') keys[found++]=out.key;
    }
    return found;
}

#include <sys/sysctl.h>

void memoryStats(double *values){
    vm_statistics64_data_t v;
    mach_msg_type_number_t count=HOST_VM_INFO64_COUNT;
    host_t host=mach_host_self();
    kern_return_t status=host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&v,&count);
    mach_port_deallocate(mach_task_self(),host);
    // VM counters use kernel pages.
    if(!status){
        values[0]=((double)v.internal_page_count-v.purgeable_count)*vm_kernel_page_size;
        values[1]=(double)v.wire_count*vm_kernel_page_size;
        values[2]=(double)v.compressor_page_count*vm_kernel_page_size;
    }
    struct xsw_usage swap;
    size_t len=sizeof(swap);
    if(!sysctlbyname("vm.swapusage",&swap,&len,NULL,0)) values[3]=swap.xsu_used;
    int pressure;
    len=sizeof pressure;
    if(!sysctlbyname("kern.memorystatus_vm_pressure_level",&pressure,&len,NULL,0)) values[4]=pressure;
}

#include <libproc.h>
#include <net/if.h>
#include <net/if_mib.h>
#include <mach/mach_time.h>
#include <stdlib.h>

int interfaceBytes(uint64_t *totals) {
    struct if_nameindex *list=if_nameindex();
    if(!list) return 0;
    int found=0;
    totals[0]=totals[1]=0;
    for(struct if_nameindex *p=list;p->if_index;p++){
        if(strncmp(p->if_name,"en",2)) continue;
        struct ifmibdata d={0};
        size_t len=sizeof d;
        int mib[]={CTL_NET,PF_LINK,NETLINK_GENERIC,IFMIB_IFDATA,(int)p->if_index,IFDATA_GENERAL};
        if(sysctl(mib,6,&d,&len,NULL,0) || len<sizeof d) continue;
        totals[0]+=d.ifmd_data.ifi_ibytes;
        totals[1]+=d.ifmd_data.ifi_obytes;
        found++;
    }
    if_freenameindex(list);
    return found;
}

// proc_taskinfo times are Mach ticks. A zero start time marks an inaccessible PID.
int processReadings(ProcessReading **result) {
    *result=NULL;
    int capacity=proc_listallpids(NULL,0)+128;
    if(capacity<=0) return 0;
    int *ids=calloc(capacity,sizeof(int));
    if(!ids) return 0;
    int count=proc_listallpids(ids,capacity*sizeof(int));
    if(count<=0 || count>capacity) { free(ids); return 0; }
    ProcessReading *items=calloc(count,sizeof(*items));
    if(!items) { free(ids); return 0; }
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    double scale=(double)timebase.numer/timebase.denom/1e9;
    for(int i=0;i<count;i++){
        struct proc_taskallinfo info;
        ProcessReading *row=items+i;
        row->pid=ids[i];
        if(proc_pidinfo(ids[i],PROC_PIDTASKALLINFO,0,&info,sizeof info)!=sizeof info) continue;
        struct proc_bsdinfo *b=&info.pbsd;
        row->start=b->pbi_start_tvsec*1000000+b->pbi_start_tvusec;
        row->cpuSeconds=(info.ptinfo.pti_total_user+info.ptinfo.pti_total_system)*scale;
        row->residence=info.ptinfo.pti_resident_size;
        strlcpy(row->name,b->pbi_name[0]?b->pbi_name:b->pbi_comm,sizeof(row->name));
    }
    free(ids);
    *result=items;
    return count;
}

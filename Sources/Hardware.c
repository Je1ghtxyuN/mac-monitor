#include "Hardware.h"
#include <mach/mach.h>
#include <IOKit/IOKitLib.h>
#include <string.h>

int readLoads(double *loads, int limit) {
    static uint32_t last[128][CPU_STATE_MAX];
    static int previous;
    processor_info_array_t ticks;
    natural_t n;
    mach_msg_type_number_t count;
    if (host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &n, &ticks, &count)) return 0;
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


// AppleSMC user client ABI. Only key metadata (9) and value reads (5).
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

float sensor(const char *key){
    static io_connect_t port;
    if(!port){
        io_service_t svc=IOServiceGetMatchingService(0,IOServiceMatching("AppleSMC"));
        if(!svc) return -1;
        int err=IOServiceOpen(svc,mach_task_self(),0,&port);
        IOObjectRelease(svc);
        if(err) return -1;
    }
    Message in={0},out={0};
    for(int i=0;i<4;i++) in.key=(in.key<<8)|key[i];
    in.cmd=9;
    if(!request(port,&in,&out)||out.info.size!=4||out.info.type!=0x666c7420) return -1;
    in.info.size=4;
    in.cmd=5;
    if(!request(port,&in,&out)) return -1;
    float f;
    memcpy(&f,out.data,4);
    return f;
}

#include <sys/sysctl.h>

void memoryStats(double *values){
    vm_statistics64_data_t v;
    mach_msg_type_number_t count=HOST_VM_INFO64_COUNT;
    if(!host_statistics64(mach_host_self(),HOST_VM_INFO64,(host_info64_t)&v,&count)){
        values[0]=((double)v.internal_page_count-v.purgeable_count)*vm_page_size;
        values[1]=(double)v.wire_count*vm_page_size;
        values[2]=(double)v.compressor_page_count*vm_page_size;
    }
    struct xsw_usage swap;
    size_t len=sizeof(swap);
    if(!sysctlbyname("vm.swapusage",&swap,&len,NULL,0)) values[3]=swap.xsu_used;
    int pressure;
    len=sizeof pressure;
    if(!sysctlbyname("kern.memorystatus_vm_pressure_level",&pressure,&len,NULL,0)) values[4]=pressure;
}

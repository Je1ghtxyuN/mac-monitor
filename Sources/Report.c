#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <ctype.h>
#include <string.h>
#include "Hardware.h"

typedef CFDictionaryRef Dict;
typedef CFStringRef Str;
static Dict (*copyGroup)(Str,Str,uint64_t,uint64_t,uint64_t);
static void (*merge)(Dict,Dict,void*);
static CFTypeRef (*subscribe)(void*,Dict,Dict*,uint64_t,void*);
static Dict (*sample)(CFTypeRef,Dict,void*);
static Dict (*difference)(Dict,Dict,void*);
static Str (*nameOf)(Dict),(*groupOf)(Dict),(*unitOf)(Dict);
static int64_t (*valueOf)(Dict,int), (*duration)(Dict,int);
static int (*stateCount)(Dict);

static CFTypeRef subscription;
static Dict channels,previous;
static double mhz[3][64];
static int tableSize[3];

// pmgr uses Hz or kHz depending on chip and cluster.
static double frequency(uint32_t raw) {
    double value = raw > 100000000 ? raw/1e6 : raw/1e3;
    return value >= 100 && value <= 8000 ? value : 0;
}

static int cluster(const char *key, const char *base) {
    size_t n=strlen(base);
    if(strncmp(key,base,n)) return 0;
    for(const char *p=key+n;*p;p++) if(!isdigit((unsigned char)*p)) return 0;
    return 1;
}

static void prepare(void){
    void *lib=dlopen("/usr/lib/libIOReport.dylib",RTLD_LAZY);
    if(!lib) return;
#define LOAD(fn, suffix) if(!(fn=dlsym(lib,"IOReport" #suffix))) return
    LOAD(copyGroup,CopyChannelsInGroup);
    LOAD(merge,MergeChannels);
    LOAD(subscribe,CreateSubscription);
    LOAD(sample,CreateSamples);
    LOAD(difference,CreateSamplesDelta);
    LOAD(groupOf,ChannelGetGroup);
    LOAD(nameOf,ChannelGetChannelName);
    LOAD(unitOf,ChannelGetUnitLabel);
    LOAD(valueOf,SimpleGetIntegerValue);
    LOAD(duration,StateGetResidency);

    LOAD(stateCount,StateGetCount);
    channels=copyGroup(CFSTR("Energy Model"),NULL,0,0,0);
    if(!channels) return;
    Str groups[]={CFSTR("CPU Stats"),CFSTR("GPU Stats")};
    Str sub[]={CFSTR("CPU Complex Performance States"),CFSTR("GPU Performance States")};
    for(int i=0;i<2;i++){
        Dict extra=copyGroup(groups[i],sub[i],0,0,0);
        if(extra){merge(channels,extra,NULL); CFRelease(extra);}
    }
    Dict selected=NULL;
    subscription=subscribe(NULL,channels,&selected,0,NULL);
    io_service_t pm=IOServiceGetMatchingService(0,IOServiceNameMatching("pmgr"));
    if(!pm) return;
    Str tables[]={CFSTR("voltage-states1-sram"),CFSTR("voltage-states5-sram"),CFSTR("voltage-states9")};
    for(int i=0;i<3;i++){
        CFDataRef d=IORegistryEntryCreateCFProperty(pm,tables[i],NULL,0);
        if(!d && i==2) d=IORegistryEntryCreateCFProperty(pm,CFSTR("voltage-states9-sram"),NULL,0);
        if(!d) continue;
        if(CFGetTypeID(d)==CFDataGetTypeID()){
            for(int j=0;j<64 && (j+1)*8<=CFDataGetLength(d);j++){
                uint32_t hz;
                memcpy(&hz,CFDataGetBytePtr(d)+8*j,4);
                mhz[i][j]=frequency(hz);
                tableSize[i]=j+1;
            }
        }
        CFRelease(d);
    }
    IOObjectRelease(pm);
}

void measure(double *out,double seconds){
    static int tried;
    if(!tried){tried=1;prepare();}
    if(!subscription) return;
    Dict next=sample(subscription,channels,NULL);
    if(!next){ if(previous) CFRelease(previous); previous=NULL; return; }
    Dict delta=previous?difference(previous,next,NULL):NULL;
    if(previous) CFRelease(previous);
    previous=next;
    if(!delta) return;
    double weighted[3]={0},total[3]={0}, gpuFallback=-1;
    CFArrayRef list=CFDictionaryGetValue(delta,CFSTR("IOReportChannels"));
    for(int i=0;list && i<CFArrayGetCount(list);i++){
        Dict item=CFArrayGetValueAtIndex(list,i);
        char key[128]={0},unit[64]={0};
        if(!nameOf(item)||!groupOf(item)) continue;
        CFStringGetCString(nameOf(item),key,sizeof key,kCFStringEncodingUTF8);
        // Multi-die channels may be prefixed with a die index.
        const char *name=key;
        if(key[0]=='D' && isdigit((unsigned char)key[1]) && key[2]==' ') name+=3;
        if(CFEqual(groupOf(item),CFSTR("Energy Model"))){
            if(unitOf(item)) CFStringGetCString(unitOf(item),unit,sizeof unit,kCFStringEncodingUTF8);
            int64_t energy=valueOf(item,0);
            const char *names[]={"CPU Energy","GPU","ANE","DRAM"};
            double unitScale=!strcmp(unit,"mJ")?1e-3:!strcmp(unit,"uJ")?1e-6:!strcmp(unit,"nJ")?1e-9:0;
            if(seconds>0 && unitScale>0 && energy>=0){
                double watts=energy*unitScale/seconds;
                for(int k=0;k<4;k++) {
                    if(!strcmp(name,names[k])) out[k]=(out[k]<0?0:out[k])+watts;
                }
                if(!strcmp(name,"GPU Energy")) gpuFallback=(gpuFallback<0?0:gpuFallback)+watts;
            }
            continue;
        }
        int type=cluster(name,"ECPU")?0:cluster(name,"PCPU")?1:cluster(name,"GPUPH")?2:-1;
        if(type<0) continue;
        int count=stateCount(item);
        // Ignore ambiguous tables. CPU tables usually omit IDLE; GPU includes OFF.
        int offset=count-tableSize[type];
        if(offset!=1 && !(offset==0 && mhz[type][0]==0)) continue;
        for(int j=1;j<count;j++){
            double freq=mhz[type][j-offset];
            int64_t ticks=duration(item,j);
            if(freq>0 && ticks>0){weighted[type]+=freq*ticks; total[type]+=ticks;}
        }
    }
    if(out[1]<0) out[1]=gpuFallback;
    for(int i=0;i<3;i++) if(total[i]>0) out[4+i]=weighted[i]/total[i];
    CFRelease(delta);
}

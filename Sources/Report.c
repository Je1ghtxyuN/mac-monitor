#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <stdio.h>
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
        if(!d) continue;
        if(CFGetTypeID(d)==CFDataGetTypeID()){
            for(int j=0;j<64 && (j+1)*8<=CFDataGetLength(d);j++){
                uint32_t hz;
                memcpy(&hz,CFDataGetBytePtr(d)+8*j,4);
                mhz[i][j]=hz/(i==2?1e6:1e3);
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
    if(!next) return;
    Dict delta=previous?difference(previous,next,NULL):NULL;
    if(previous) CFRelease(previous);
    previous=next;
    if(!delta) return;
    CFArrayRef list=CFDictionaryGetValue(delta,CFSTR("IOReportChannels"));
    for(int i=0;list && i<CFArrayGetCount(list);i++){
        Dict item=CFArrayGetValueAtIndex(list,i);
        char key[128]={0},unit[64]={0};
        if(!nameOf(item)||!groupOf(item)) continue;
        CFStringGetCString(nameOf(item),key,sizeof key,kCFStringEncodingUTF8);
        if(CFEqual(groupOf(item),CFSTR("Energy Model"))){
            if(unitOf(item)) CFStringGetCString(unitOf(item),unit,sizeof unit,kCFStringEncodingUTF8);
            int64_t energy=valueOf(item,0);
            const char *names[]={"CPU Energy","GPU","ANE","DRAM"};
            if(seconds>0 && !strcmp(unit,"mJ") && energy>=0){
                for(int k=0;k<4;k++) if(!strcmp(key,names[k])) out[k]=energy/1000.0/seconds;
            }
            continue;
        }
        // M4: state 0 is IDLE (CPU) or OFF (GPU). GPU table includes OFF.
        int type=!strcmp(key,"ECPU")?0:!strcmp(key,"PCPU")?1:!strcmp(key,"GPUPH")?2:-1;
        if(type<0) continue;
        double weighted=0,total=0;
        for(int j=1;j<stateCount(item) && j<64;j++){
            double freq=mhz[type][type==2?j:j-1];
            int64_t ticks=duration(item,j);
            if(freq>0 && ticks>0){weighted+=freq*ticks; total+=ticks;}
        }
        if(total>0) out[4+type]=weighted/total;
    }
    CFRelease(delta);
}

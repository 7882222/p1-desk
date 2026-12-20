#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hid/IOHIDManager.h>
#include <IOKit/hid/IOHIDKeys.h>
#include <stdio.h>
#include <stdint.h>
#include <time.h>
#include <stdlib.h>

static void message(const char *kind, unsigned status) {
    printf("{\"kind\":\"%s\",\"status\":%u}\n",kind,status); fflush(stdout);
}
static void matched(void *ctx, IOReturn result, void *sender, IOHIDDeviceRef dev){
    message("attached",(unsigned)result);
}
static void removed(void *ctx, IOReturn result, void *sender, IOHIDDeviceRef dev){
    message("detached",(unsigned)result);
}
static void report(void *ctx, IOReturn result, void *sender, IOHIDReportType type,
                   uint32_t reportID, uint8_t *bytes, CFIndex length){
    if (result!=kIOReturnSuccess || (reportID!=0x41 && reportID!=0x55)) return;
    if (length<0 || length>4096) return;
    struct timespec t; clock_gettime(CLOCK_REALTIME,&t);
    printf("{\"kind\":\"report\",\"reportID\":%u,\"time\":%.6f,\"length\":%ld,\"hex\":\"",
      reportID,(double)t.tv_sec+(double)t.tv_nsec/1e9,(long)length);
    for(CFIndex i=0;i<length;i++) printf("%02X",bytes[i]);
    printf("\"}\n"); fflush(stdout);
}
int main(void) {
    setvbuf(stdout,NULL,_IOLBF,0);
    IOHIDManagerRef m=IOHIDManagerCreate(kCFAllocatorDefault,kIOHIDOptionsTypeNone);
    if(!m){message("error",1);return 1;}
    int vid=0x3547,pid=0x0409;
    CFNumberRef v=CFNumberCreate(NULL,kCFNumberIntType,&vid),p=CFNumberCreate(NULL,kCFNumberIntType,&pid);
    const void *keys[]={CFSTR(kIOHIDVendorIDKey),CFSTR(kIOHIDProductIDKey)};
    const void *values[]={v,p};
    CFDictionaryRef match=CFDictionaryCreate(NULL,keys,values,2,&kCFTypeDictionaryKeyCallBacks,&kCFTypeDictionaryValueCallBacks);
    IOHIDManagerSetDeviceMatching(m,match);
    CFRelease(match);CFRelease(v);CFRelease(p);
    IOHIDManagerRegisterDeviceMatchingCallback(m,matched,NULL);
    IOHIDManagerRegisterDeviceRemovalCallback(m,removed,NULL);
    IOHIDManagerRegisterInputReportCallback(m,report,NULL);
    IOHIDManagerScheduleWithRunLoop(m,CFRunLoopGetCurrent(),kCFRunLoopDefaultMode);
    IOReturn r=IOHIDManagerOpen(m,kIOHIDOptionsTypeNone);
    if(r!=kIOReturnSuccess){message("error",(unsigned)r);CFRelease(m);return 2;}
    message("ready",0);
    CFRunLoopRun();
    IOHIDManagerUnscheduleFromRunLoop(m,CFRunLoopGetCurrent(),kCFRunLoopDefaultMode);
    IOHIDManagerClose(m,kIOHIDOptionsTypeNone); CFRelease(m);
    return 0;
}

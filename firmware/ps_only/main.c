// Cortex-A9 standalone baseline. No DMA, PL register or accelerator access.
#include "reference.inc"
#include <stdio.h>
#include "fixtures.h"
#ifdef HOST_REPLAY
#include "replay.h"
#else
#include "xil_io.h"
#include "ff.h"
#include "xiltimer.h"
#include "xil_printf.h"
#endif
#define EVENT_CAP 12000
static short input[650000] __attribute__((aligned(64)));
static Event beats[EVENT_CAP];

static int load_record(void) {
    static FATFS fs;
    static FIL file;
    if (f_mount(&fs,"0:/",1)!=FR_OK) return -1;
    if (f_open(&file,"0:/ECG.BIN",FA_READ)!=FR_OK) return -2;
    if (f_size(&file)<2 || f_size(&file)>sizeof input || (f_size(&file)&1)) {
        f_close(&file);
        return -3;
    }
    unsigned size=(unsigned)f_size(&file);
    for (unsigned off=0; off<size;) {
        UINT len=size-off>32768 ? 32768 : size-off;
        UINT received=0;
        if (f_read(&file,(unsigned char *)input+off,len,&received)!=FR_OK || received!=len) {
            f_close(&file);
            return -4;
        }
        off+=received;
    }
    return f_close(&file)==FR_OK ? (int)(size/2) : -5;
}


// Measure the same fixed-point C function as in the combined application.
static int benchmark(const char *name, const short *samples, int n,
                     const int expected[][4], int expected_count) {
    xil_printf("PS_CASE %s samples=%d\r\n",name,n);
    if (samples != input)
        for (int j=0;j<n;++j) input[j]=samples[j];
    uint32_t first=0;
    for (int trial=1;trial<=3;++trial) {
        XTime a=0,b=0;
        XTime_GetTime(&a);
        int nb=run_ecg(input,n,0,beats,EVENT_CAP);
        XTime_GetTime(&b);
        if (b<=a || nb<0 || (expected && nb!=expected_count)) {
            xil_printf("FAIL timer or count %d\r\n",nb);
            return 1;
        }
        unsigned count[8]={0};
        uint32_t h=0;
        for(int j=0;j<nb;++j) {
            Event e=beats[j];
            int fields[4]={e.r,e.rr,e.width,e.label&7};
            for(int k=0;k<4;++k) {
                if(expected && fields[k]!=expected[j][k]) {
                    xil_printf("FAIL reference event %d field %d\r\n",j,k);
                    return 1;
                }
                h=h*31u+(uint32_t)fields[k];
            }
            ++count[fields[3]];
        }
        if(trial==1) first=h;
        if(h!=first) {xil_printf("FAIL repeatability\r\n");return 1;}
        uint64_t dt=b-a;
        xil_printf("PSRUN,%s,%d,%d,%u,%u,%u,%d,%u,%u,%u,%u,%u,%u,%u\r\n",
            name,trial,n,(unsigned)COUNTS_PER_SECOND,(unsigned)(dt>>32),(unsigned)dt,nb,
            count[0],count[1],count[2],count[3],count[7],(unsigned)(h>>16),(unsigned)(h&65535));
    }
    return 0;
}
#define TEST(x) benchmark(#x,x##_data,sizeof(x##_data)/sizeof(short),x##_gold,sizeof(x##_gold)/sizeof(x##_gold[0]))
int main(void) {
    xil_printf("PS ONLY - no accelerator calls\r\n");
    /* Zynq-7000 Cortex-A9 standalone. Preserve the running count. */
#ifndef HOST_REPLAY
    const UINTPTR timer_control = 0xF8F00208U;
    u32 ctrl = Xil_In32(timer_control);
    if (!(ctrl & 1U)) Xil_Out32(timer_control,ctrl | 1U);
    xil_printf("GT control before=%x after=%x\r\n",ctrl,Xil_In32(timer_control));
#endif

    if(TEST(fast)||TEST(slow)||TEST(pvc)) return 1;
    int n=load_record();
    if(n<=0) {xil_printf("FAIL SD read %d\r\n",n);return 2;}
    if(benchmark("Full",input,n,NULL,0)) return 3;
    xil_printf("PS_DONE 4 cases x 3 trials\r\n");
    return 0;
}

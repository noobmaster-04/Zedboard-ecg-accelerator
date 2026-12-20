// ZedBoard standalone Cortex-A9. Reset the PL before each new record.
#include "reference.inc"
#include "ecg_cases.h"
#include <stdio.h>
#ifdef HOST_REPLAY
#include "../stress/replay.h"
#else
#include "xparameters.h"
#include "xaxidma.h"
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xiltimer.h"
#if ECG_TEST_CASE == 0
#include "ff.h"
#endif
#endif

#define MAX_SAMPLES 650000
#define CHUNK 4096
#define EVENT_CAP 12000
#define ALIGNED __attribute__((aligned(64)))
static short input[MAX_SAMPLES] ALIGNED;
static Event beats[EVENT_CAP];
static u32 tx[CHUNK] ALIGNED;
static u32 rx[7*CHUNK+16] ALIGNED;
static XAxiDma dma;

static int load_record(void) {
#if ECG_TEST_CASE
    const int count = (int)(sizeof test_samples / sizeof test_samples[0]);
    if (count > MAX_SAMPLES) return -6;
    for (int i=0; i<count; ++i) input[i]=test_samples[i];
    return count;
#else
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
#endif
}

static int transfer(unsigned count) {
    // Include every cache line touched by the receive buffer. Post S2MM first.
    Xil_DCacheFlushRange((UINTPTR)tx,4*count);
    Xil_DCacheFlushRange((UINTPTR)rx,sizeof rx);
    if (XAxiDma_SimpleTransfer(&dma,(UINTPTR)rx,sizeof rx,XAXIDMA_DEVICE_TO_DMA)!=XST_SUCCESS)
        return -1;
    if (XAxiDma_SimpleTransfer(&dma,(UINTPTR)tx,4*count,XAXIDMA_DMA_TO_DEVICE)!=XST_SUCCESS)
        return -2;
    unsigned polls=0;
    XTime start=0,now=0;
    XTime_GetTime(&start);
    while (XAxiDma_Busy(&dma,XAXIDMA_DEVICE_TO_DMA) ||
           XAxiDma_Busy(&dma,XAXIDMA_DMA_TO_DEVICE)) {
        XTime_GetTime(&now);
        if (++polls>=100000000u || now-start>2ULL*COUNTS_PER_SECOND) return -3;
    }
    Xil_DCacheInvalidateRange((UINTPTR)rx,sizeof rx);
    unsigned bytes=XAxiDma_ReadReg(dma.RegBase+XAXIDMA_RX_OFFSET,XAXIDMA_BUFFLEN_OFFSET);
    if ((bytes&3) || bytes>sizeof rx) return -4;
    return (int)(bytes/4);
}

int main(void) {
#ifdef SDT
    XAxiDma_Config *cfg=XAxiDma_LookupConfig(XPAR_XAXIDMA_0_BASEADDR);
#else
    XAxiDma_Config *cfg=XAxiDma_LookupConfig(0);
#endif
    if (!cfg || XAxiDma_CfgInitialize(&dma,cfg)!=XST_SUCCESS || XAxiDma_HasSg(&dma)) {
        xil_printf("FAIL DMA configuration\r\n");
        return 1;
    }
    xil_printf("CASE %s ID %d\r\n",CASE_NAME,ECG_TEST_CASE);
    unsigned classes[8]={0};
    int n=load_record();
    if (n<=0) {
        xil_printf("FAIL ECG.BIN load %d\r\n",n);
        return 2;
    }
    xil_printf("BEGIN samples %d tx %x rx %x\r\n",n,(unsigned)(UINTPTR)tx,(unsigned)(UINTPTR)rx);
    /* Zynq-7000 Cortex-A9 standalone. Preserve the running count. */
#ifndef HOST_REPLAY
    const UINTPTR timer_control = 0xF8F00208U;
    u32 ctrl = Xil_In32(timer_control);
    if (!(ctrl & 1U)) Xil_Out32(timer_control,ctrl | 1U);
    xil_printf("GT control before=%x after=%x\r\n",ctrl,Xil_In32(timer_control));
#endif
    XTime a=0,b=0,c=0,d=0;
    XTime warm=0,probe=0;
    XTime_GetTime(&warm);
    for (volatile unsigned i=0;i<10000U;++i) {}
    XTime_GetTime(&probe);
    xil_printf("CLOCK Hz=%u probe_ticks=%u\r\n",(unsigned)COUNTS_PER_SECOND,(unsigned)(probe-warm));
    int timing_ok=(COUNTS_PER_SECOND>0);
    XTime_GetTime(&a);
    int nb=run_ecg(input,n,0,beats,EVENT_CAP);
    XTime_GetTime(&b);
    if (nb<0) {
        xil_printf("FAIL ARM event capacity\r\n");
        return 3;
    }

#if ECG_TEST_CASE
    if (nb != EXPECTED_COUNT) {
        xil_printf("FAIL Python vs ARM count %d expected %d\r\n",nb,EXPECTED_COUNT);
        return 11;
    }
#endif
    int pos=0,ev=0;
    uint32_t event_check=0;
    uint64_t dma_ticks=0,pl_cycles=0;
    while (pos<n) {
        int len=n-pos>CHUNK ? CHUNK : n-pos;
        // Time packing, cache maintenance, both DMA channels and polling.
        // Exclude serial output, SD access and correctness checks.
        XTime_GetTime(&c);
        for (int i=0;i<len;i++) tx[i]=(uint16_t)input[pos+i];
        int words=transfer(len);
        XTime_GetTime(&d);
        if (d<=c) timing_ok=0;
        else dma_ticks+=d-c;
        if (words<3 || words>7*len+3 || rx[words-3]!=0xff000000u) {
            xil_printf("FAIL DMA offset %d words %d\r\n",pos,words);
            return 4;
        }
        pl_cycles+=((uint64_t)rx[words-1]<<32)|rx[words-2];
        int traces=0;
        for (int i=0;i<words-3;) {
            u32 h=rx[i++];
            if ((h>>24)==0x80 && i+2<=words-3 && ev<nb) {
                int r=rx[i++],rr=rx[i++],w=h&65535,l=(h>>16)&7;
                Event e=beats[ev++];
                if (e.r!=r || e.rr!=rr || e.width!=w || (e.label&7)!=l) {
                    xil_printf("FAIL ARM event %d\r\n",ev-1);
                    return 6;
                }
#if ECG_TEST_CASE
                const int *ref=expected_events[ev-1];
                if (r!=ref[0] || rr!=ref[1] || w!=ref[2] || l!=ref[3]) {
                    xil_printf("FAIL Python event %d\r\n",ev-1);
                    return 12;
                }
#endif
                ++classes[l];
                event_check = event_check*31u + (uint32_t)r;
                event_check = event_check*31u + (uint32_t)rr;
                event_check = event_check*31u + (uint32_t)w;
                event_check = event_check*31u + (uint32_t)l;
                xil_printf("B,%d,%d,%d,%d\r\n",r,rr,w,l);
            } else if (h<0x40000u && traces<len) {
                ++traces; /* retain trace accounting, skip UART samples */
            } else {
                xil_printf("FAIL packet offset %d\r\n",pos);
                return 7;
            }
        }
        if (traces!=len) {
            xil_printf("FAIL trace count %d\r\n",traces);
            return 8;
        }
        pos+=len;
    }
    if (ev!=nb) {
        xil_printf("FAIL event counts PL=%d ARM=%d\r\n",ev,nb);
        return 9;
    }
    // Use decimal 32-bit halves to avoid dependence on BSP long long formatting.
    uint64_t arm=b-a;
    xil_printf("CLASSES normal=%u brady=%u tachy=%u pvc_candidate=%u unknown=%u\r\n",
        classes[0],classes[1],classes[2],classes[3],classes[7]);
#if ECG_TEST_CASE
    xil_printf("MATCH Python ARM PL events=%d\r\n",ev);
#endif
    xil_printf("COUNTS ARM=%d PL=%d\r\n",nb,ev);
    if (timing_ok && b>a && dma_ticks && pl_cycles) {
    xil_printf("PERF,%d,%u,%u,%u,%u,%u,%u,%u\r\n",n,(unsigned)COUNTS_PER_SECOND,
        (unsigned)(arm>>32),(unsigned)arm,(unsigned)(dma_ticks>>32),(unsigned)dma_ticks,
        (unsigned)(pl_cycles>>32),(unsigned)pl_cycles);
    } else {
        xil_printf("TIMING_INVALID,%d\r\n",n);
        xil_printf("ARM ticks hi=%u lo=%u DMA ticks hi=%u lo=%u PL cycles hi=%u lo=%u\r\n",
            (unsigned)(arm>>32),(unsigned)arm,(unsigned)(dma_ticks>>32),(unsigned)dma_ticks,
            (unsigned)(pl_cycles>>32),(unsigned)pl_cycles);
    }
    xil_printf("BEATCHECK,%u,%u\r\n",(unsigned)(event_check>>16),(unsigned)(event_check&65535u));
    xil_printf("PASS beats %d\r\n",ev);
    return 0;
}

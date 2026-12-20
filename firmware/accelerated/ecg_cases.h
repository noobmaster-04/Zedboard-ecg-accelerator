#ifndef ECG_CASES_H
#define ECG_CASES_H
// 1 fast | 2 slow | 3 PVC candidate | 0 existing SD recording (read only)
#ifndef ECG_TEST_CASE
#define ECG_TEST_CASE 1
#endif
#if ECG_TEST_CASE == 1
#include "fast.h"
#elif ECG_TEST_CASE == 2
#include "slow.h"
#elif ECG_TEST_CASE == 3
#include "pvc.h"
#elif ECG_TEST_CASE == 0
#define CASE_NAME "SD"
#else
#error Choose ECG_TEST_CASE 0, 1, 2 or 3
#endif
#if ECG_TEST_CASE
#define EXPECTED_COUNT ((int)(sizeof expected_events / sizeof expected_events[0]))
#endif
#endif

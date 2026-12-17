#include <stdint.h>
#include <stddef.h>

int readLoads(double *loads, int limit);
float sensor(const char *key);
int discoverSensors(uint32_t *keys, int capacity);
void measure(double *values,double seconds);
void memoryStats(double *values);
int interfaceBytes(uint64_t *totals);

typedef struct {
    int32_t pid;
    uint64_t start, residence;
    double cpuSeconds;
    char name[64];
} ProcessReading;
int processReadings(ProcessReading **result);

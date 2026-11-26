// Loads the library dawn/build.sh built and creates a WebGPU instance with it, which needs no graphics card.
// The two functions are declared here so the check doesn't depend on Dawn's generated headers.
#include <stdio.h>

typedef struct WGPUInstanceImpl* WGPUInstance;
WGPUInstance wgpuCreateInstance(const void* descriptor);
void wgpuInstanceRelease(WGPUInstance instance);

int main(void) {
    WGPUInstance instance = wgpuCreateInstance(NULL);
    if (instance == NULL) {
        fprintf(stderr, "dawn: the library loaded but created no instance\n");
        return 1;
    }
    wgpuInstanceRelease(instance);
    puts("dawn: the library loads and creates an instance");
    return 0;
}

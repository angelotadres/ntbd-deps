# Loads the library dawn/build.sh built and creates a WebGPU instance with it, which needs no graphics card.
import ctypes
import sys

dawn = ctypes.CDLL(sys.argv[1])
dawn.wgpuCreateInstance.argtypes = [ctypes.c_void_p]
dawn.wgpuCreateInstance.restype = ctypes.c_void_p
dawn.wgpuInstanceRelease.argtypes = [ctypes.c_void_p]
dawn.wgpuInstanceRelease.restype = None

instance = dawn.wgpuCreateInstance(None)
if not instance:
    sys.exit("dawn: the library loaded but created no instance")
dawn.wgpuInstanceRelease(instance)
print("dawn: the library loads and creates an instance")

// Link stand-in for the two host-memory functions of oneflow/core/memory/memory_allocator.cpp.
// oneflow/core/common/tensor_buffer.cpp references them, but the real file pulls in the VM and the
// ep device managers (the whole framework core). They are not on any fuzzed path: none of the
// targets allocates a TensorBuffer. The real implementation is aligned_alloc/free plus a CHECK.
#include <cstdlib>

#include "oneflow/core/memory/memory_allocator.h"

namespace oneflow {
void* MemoryAllocatorImpl::AllocateUnPinnedHostMem(size_t size) { return std::malloc(size); }
void MemoryAllocatorImpl::DeallocateUnPinnedHostMem(void* ptr) { std::free(ptr); }
}  // namespace oneflow

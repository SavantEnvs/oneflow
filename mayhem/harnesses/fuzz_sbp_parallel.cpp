// Fuzzes OneFlow's SBP signature string parsers (oneflow/core/job/sbp_parallel.cpp):
// ParseNdSbpFromLongString ("S(0),B,P"), used by parallel_cast / nccl logical ops and the
// distributed data utilities, and ParseSbpParallelFromString for a single component; on success the
// parsed message is printed back with NdSbpToLongString / SbpParallelToString.
#include <cstdint>
#include <string>

#include "oneflow/core/job/sbp_parallel.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  const std::string s((const char*)data, size);
  oneflow::NdSbp nd_sbp;
  if (oneflow::ParseNdSbpFromLongString(s, &nd_sbp)) { (void)oneflow::NdSbpToLongString(nd_sbp); }
  oneflow::SbpParallel sbp;
  if (oneflow::ParseSbpParallelFromString(s, &sbp)) { (void)oneflow::SbpParallelToString(sbp); }
  return 0;
}

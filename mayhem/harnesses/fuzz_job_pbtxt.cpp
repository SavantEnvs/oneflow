// Fuzzes OneFlow's protobuf text-format reader (oneflow::TxtString2PbMessage,
// oneflow/core/common/protobuf.cpp) on the Job schema (oneflow/core/job/job.proto: job config,
// placement, net/op confs), then prints the parsed message back with PbMessage2TxtString.
#include <cstdint>
#include <string>

#include <google/protobuf/stubs/logging.h>
#include "oneflow/core/common/protobuf.h"
#include "oneflow/core/job/job.pb.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
  // Parse errors are reported through libprotobuf's log handler; silence it once (it never
  // changes afterwards, so every input sees the same setting).
  google::protobuf::SetLogHandler(nullptr);
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  oneflow::Job job;
  if (oneflow::TxtString2PbMessage(std::string((const char*)data, size), &job)) {
    (void)oneflow::PbMessage2TxtString(job);
  }
  return 0;
}

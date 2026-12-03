// Fuzzes oneflow::hardware::NodeDeviceDescriptor::Deserialize, the parser for the per-node device
// descriptor blob that every rank publishes to and reads back from the control KV store
// (NodeDeviceDescriptorManager). Input: the serialized JSON text (host memory size, a list of
// device classes each carrying its own serialized device list, and an hwloc XML topology).
// The device classes (net_socket, net_ib) register through static initialisers in
// oneflow/core/hardware/*_class.cpp, which build.sh links as objects.
#include <cstdint>
#include <string>

#include "nlohmann/json.hpp"
#include "oneflow/core/hardware/node_device_descriptor.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  try {
    auto desc =
        oneflow::hardware::NodeDeviceDescriptor::Deserialize(std::string((const char*)data, size));
    if (desc) {
      std::string out;
      desc->Serialize(&out);
    }
  } catch (const nlohmann::json::exception&) {
    // nlohmann::json reports malformed JSON and missing/mistyped keys by throwing
    // json::exception (its documented error contract); that is a rejected input, not a bug.
    return -1;
  }
  return 0;
}

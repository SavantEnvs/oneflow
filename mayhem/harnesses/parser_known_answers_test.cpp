// Known-answer tests for the three parsers the fuzz targets reach (run by mayhem/test.sh next to
// upstream's own oneflow/core/common/*_test.cpp gtests). Each test asserts the parsed values, so
// a no-op or exit(0) "fix" fails.
#include <string>

#include <gtest/gtest.h>
#include "oneflow/core/common/protobuf.h"
#include "oneflow/core/hardware/node_device_descriptor.h"
#include "oneflow/core/job/job.pb.h"
#include "oneflow/core/job/sbp_parallel.h"

namespace oneflow {

TEST(SbpParallelParse, Single) {
  SbpParallel sbp;
  ASSERT_TRUE(ParseSbpParallelFromString("S(3)", &sbp));
  ASSERT_TRUE(sbp.has_split_parallel());
  EXPECT_EQ(sbp.split_parallel().axis(), 3);
  SbpParallel big;
  ASSERT_TRUE(ParseSbpParallelFromString("S(12)", &big));
  EXPECT_EQ(big.split_parallel().axis(), 12);
  SbpParallel b;
  ASSERT_TRUE(ParseSbpParallelFromString("B", &b));
  EXPECT_TRUE(b.has_broadcast_parallel());
  SbpParallel p;
  ASSERT_TRUE(ParseSbpParallelFromString("P", &p));
  EXPECT_TRUE(p.has_partial_sum_parallel());
  SbpParallel bad;
  EXPECT_FALSE(ParseSbpParallelFromString("S(x)", &bad));
  EXPECT_FALSE(ParseSbpParallelFromString("Q", &bad));
  EXPECT_FALSE(ParseSbpParallelFromString("", &bad));
}

TEST(SbpParallelParse, NdRoundTrip) {
  NdSbp nd;
  ASSERT_TRUE(ParseNdSbpFromLongString("S(0),B,P,S(10)", &nd));
  ASSERT_EQ(nd.sbp_parallel_size(), 4);
  EXPECT_EQ(nd.sbp_parallel(3).split_parallel().axis(), 10);
  EXPECT_EQ(NdSbpToLongString(nd), "S(0),B,P,S(10)");
  NdSbp bad;
  EXPECT_FALSE(ParseNdSbpFromLongString("S(0),Z", &bad));
}

TEST(NodeDeviceDescriptorParse, RoundTrip) {
  const std::string in =
      R"({"host_memory_size_bytes":123456,"classes":[{"class_name":"net_socket",)"
      R"("serialized_descriptor_list":"{\"devices\":[\"{\\\"ordinal\\\":0,\\\"name\\\":\\\"eth0\\\",)"
      R"(\\\"address\\\":\\\"10.0.0.1\\\",\\\"pci_bus_id\\\":\\\"0000:00:03.0\\\"}\"]}"}],"topology":""})";
  auto desc = hardware::NodeDeviceDescriptor::Deserialize(in);
  ASSERT_TRUE(desc != nullptr);
  EXPECT_EQ(desc->HostMemorySizeBytes(), 123456u);
  auto list = desc->GetDeviceDescriptorList("net_socket");
  ASSERT_TRUE(list != nullptr);
  ASSERT_EQ(list->DeviceCount(), 1u);
  std::string out;
  desc->Serialize(&out);
  EXPECT_NE(out.find("10.0.0.1"), std::string::npos);
  EXPECT_NE(out.find("123456"), std::string::npos);
  auto again = hardware::NodeDeviceDescriptor::Deserialize(out);
  ASSERT_TRUE(again != nullptr);
  EXPECT_EQ(again->HostMemorySizeBytes(), 123456u);
}

TEST(JobTextFormat, ParseAndPrint) {
  Job job;
  ASSERT_TRUE(TxtString2PbMessage(
      "job_conf { job_name: \"train_step\" predict_conf {} } "
      "placement { placement_group { op_set { op_name: \"conv1\" } "
      "parallel_conf { device_tag: \"cpu\" device_name: \"0:0-3\" } } }",
      &job));
  EXPECT_EQ(job.job_conf().job_name(), "train_step");
  ASSERT_EQ(job.placement().placement_group_size(), 1);
  EXPECT_EQ(job.placement().placement_group(0).op_set().op_name(0), "conv1");
  EXPECT_EQ(job.placement().placement_group(0).parallel_conf().device_name(0), "0:0-3");
  const std::string txt = PbMessage2TxtString(job);
  EXPECT_NE(txt.find("train_step"), std::string::npos);
  Job bad;
  EXPECT_FALSE(TxtString2PbMessage("job_conf { no_such_field: 1 }", &bad));
}

}  // namespace oneflow

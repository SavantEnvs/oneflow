#!/usr/bin/env bash
#
# mayhem/build.sh — OneFlow parsing subset.
#
# OneFlow's real build (CMake) is a ~1,500-TU framework core on ~17 downloaded ExternalProjects plus
# an llvm-project zip, which cannot be rebuilt inside rlenv's 450 s graded-build limit. The owner's
# decision for this repo is a minimal subset: the runtime-free parsers of untrusted bytes, compiled
# straight from upstream sources with the dependencies apt ships (protobuf, glog, fmt, nlohmann-json,
# hwloc, opencv, LLVM ADT) and half.hpp from /opt/toolchains/deps. Cold build: about a minute per
# configuration at -j16.
#
#   build-mayhem/gen/          protoc output for every oneflow/**/*.proto (outside oneflow/ir)
#   build-mayhem/fuzz/         $SANITIZER_FLAGS objects -> /mayhem/fuzz_* (+ -standalone)
#   build-mayhem/test/         normal-flag objects -> build-mayhem/oneflow_parser_tests (gtest)
#
# build-mayhem/ is covered by upstream's .gitignore (/build-*), so `git clean -ffdX` removes it.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS SRC

cd "$SRC"
B="$SRC/build-mayhem"
GEN="$B/gen"
HALF=/opt/toolchains/deps/half-2.1.0-fix-cuda-raise

# OneFlow translation units the three parsers need (the link closure of protobuf.cpp,
# sbp_parallel.cpp and node_device_descriptor.cpp without the VM, op registry or ep managers).
LIB_SRCS=(
  oneflow/core/common/balanced_splitter.cpp
  oneflow/core/common/blocking_counter.cpp
  oneflow/core/common/cached_caller.cpp
  oneflow/core/common/check.cpp
  oneflow/core/common/check_level.cpp
  oneflow/core/common/data_type.cpp
  oneflow/core/common/device_type.cpp
  oneflow/core/common/error.cpp
  oneflow/core/common/error_util.cpp
  oneflow/core/common/flat_shape.cpp
  oneflow/core/common/foreign_lock_helper.cpp
  oneflow/core/common/math_util.cpp
  oneflow/core/common/mem_util.cpp
  oneflow/core/common/nd_index.cpp
  oneflow/core/common/notifier.cpp
  oneflow/core/common/protobuf.cpp
  oneflow/core/common/range.cpp
  oneflow/core/common/registry_error.cpp
  oneflow/core/common/scalar.cpp
  oneflow/core/common/shape.cpp
  oneflow/core/common/shape_view.cpp
  oneflow/core/common/spin_counter.cpp
  oneflow/core/common/stride.cpp
  oneflow/core/common/str_util.cpp
  oneflow/core/common/tensor_buffer.cpp
  oneflow/core/common/tensor_desc.cpp
  oneflow/core/common/tensor_meta.cpp
  oneflow/core/common/util.cpp
  oneflow/core/framework/nd_sbp.cpp
  oneflow/core/job/graph_scope_vars.cpp
  oneflow/core/job/sbp_parallel.cpp
  oneflow/core/persistence/binary_in_stream_with_local_copy.cpp
  oneflow/core/persistence/binary_in_stream_without_local_copy.cpp
  oneflow/core/persistence/file_system.cpp
  oneflow/core/persistence/hadoop/hadoop_file_system.cpp
  oneflow/core/persistence/persistent_in_stream.cpp
  oneflow/core/persistence/persistent_out_stream.cpp
  oneflow/core/persistence/posix/posix_file_system.cpp
  oneflow/core/persistence/stream_scanner.cpp
  oneflow/core/persistence/tee_persistent_log_stream.cpp
  oneflow/core/rpc/lib/global_process_ctx.cpp
  oneflow/core/rpc/lib/grpc.cpp
  oneflow/core/rpc/lib/local.cpp
  oneflow/user/image/image_util.cpp
)
# Device-descriptor classes register through static initialisers: linked as objects, not from
# the archive (an archive member nothing references would be dropped).
HW_SRCS=(
  oneflow/core/hardware/basic_device_descriptor_list.cpp
  oneflow/core/hardware/device_descriptor_class.cpp
  oneflow/core/hardware/net_ib_device_descriptor_class.cpp
  oneflow/core/hardware/net_ib_device_descriptor.cpp
  oneflow/core/hardware/net_socket_device_descriptor_class.cpp
  oneflow/core/hardware/net_socket_device_descriptor.cpp
  oneflow/core/hardware/node_device_descriptor.cpp
  oneflow/core/hardware/topology_descriptor.cpp
)
TARGETS=(fuzz_node_device_descriptor fuzz_sbp_parallel fuzz_job_pbtxt)
# Upstream's own gtests that build against this subset, plus mayhem's known-answer tests.
TEST_SRCS=(
  oneflow/core/common/balanced_splitter_test.cpp
  oneflow/core/common/bfloat16_test.cpp
  oneflow/core/common/channel_test.cpp
  oneflow/core/common/container_util_test.cpp
  oneflow/core/common/data_type_converter_test.cpp
  oneflow/core/common/decorator_test.cpp
  oneflow/core/common/maybe_test.cpp
  oneflow/core/common/nd_index_offset_helper_test.cpp
  oneflow/core/common/optional_test.cpp
  oneflow/core/common/preprocessor_test.cpp
  oneflow/core/common/shape_test.cpp
  oneflow/core/common/single_thread_obj_pool_test.cpp
  oneflow/core/common/steady_vector_test.cpp
  oneflow/core/common/symbol_test.cpp
  oneflow/core/common/thread_local_guard_test.cpp
  mayhem/harnesses/parser_known_answers_test.cpp
)

INCS=(-I"$SRC" -I"$GEN" -I"$HALF/include" -I/usr/lib/llvm-19/include -I/usr/include/opencv4)
DEFS=(-DWITH_HWLOC -DRPC_BACKEND_LOCAL -DGLOG_USE_GLOG_EXPORT)
LIBS=(-L/usr/lib/llvm-19/lib -lprotobuf -lglog -lfmt -lhwloc -lLLVM-19
      -lopencv_imgcodecs -lopencv_imgproc -lopencv_core -ljpeg -lpthread -lm)

# 1) Generate the protobuf sources (always regenerated: cheap, and keeps re-runs idempotent).
rm -rf "$GEN"; mkdir -p "$GEN"
mapfile -t PROTOS < <(find oneflow -name '*.proto' -not -path 'oneflow/ir/*' | LC_ALL=C sort)
protoc --cpp_out="$GEN" -I. "${PROTOS[@]}"
mapfile -t PB_SRCS < <(cd "$GEN" && find oneflow -name '*.pb.cc' | LC_ALL=C sort)

# compile <objdir> <flags...> -- <src...>: one object per source, mirrored under <objdir>.
compile() {
  local objdir=$1; shift
  local flags=(); while [ "$1" != "--" ]; do flags+=("$1"); shift; done; shift
  printf '%s\n' "$@" | xargs -P"$MAYHEM_JOBS" -I{} bash -c '
    set -e; s="$1"; shift; o="$0/$s.o"; mkdir -p "$(dirname "$o")"
    if [ -f "$s" ]; then in="$s"; else in="'"$GEN"'/$s"; fi
    '"$CXX"' "$@" -c "$in" -o "$o"' "$objdir" {} "${flags[@]}"
}
objs() { local d=$1; shift; for s in "$@"; do echo "$d/$s.o"; done; }

# 2) Sanitized, coverage-instrumented subset + fuzz targets (+ run-once standalone reproducers).
FZ="$B/fuzz"; rm -rf "$FZ"; mkdir -p "$FZ"
# shellcheck disable=SC2206
FFLAGS=(-std=c++17 -O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -w "${INCS[@]}" "${DEFS[@]}")
compile "$FZ" "${FFLAGS[@]}" -- "${PB_SRCS[@]}" "${LIB_SRCS[@]}" "${HW_SRCS[@]}" \
  mayhem/harnesses/unpinned_host_mem.cpp
TGT_SRCS=(); for t in "${TARGETS[@]}"; do TGT_SRCS+=("mayhem/harnesses/$t.cpp"); done
compile "$FZ" "${FFLAGS[@]}" -- "${TGT_SRCS[@]}"
mapfile -t A < <(objs "$FZ" "${PB_SRCS[@]}" "${LIB_SRCS[@]}" mayhem/harnesses/unpinned_host_mem.cpp)
rm -f "$FZ/liboneflow_subset.a"; ar rcs "$FZ/liboneflow_subset.a" "${A[@]}"
mapfile -t HWO < <(objs "$FZ" "${HW_SRCS[@]}")
# shellcheck disable=SC2086
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o "$FZ/lsan_off.o"
# shellcheck disable=SC2086
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$FZ/standalone_main.o"
for t in "${TARGETS[@]}"; do
  ho="$FZ/mayhem/harnesses/$t.cpp.o"
  # shellcheck disable=SC2086
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE -o "/mayhem/$t" "$ho" "$FZ/lsan_off.o" \
    "${HWO[@]}" -Wl,--start-group "$FZ/liboneflow_subset.a" -Wl,--end-group "${LIBS[@]}"
  # shellcheck disable=SC2086
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -o "/mayhem/$t-standalone" "$ho" \
    "$FZ/standalone_main.o" "$FZ/lsan_off.o" \
    "${HWO[@]}" -Wl,--start-group "$FZ/liboneflow_subset.a" -Wl,--end-group "${LIBS[@]}"
done

# 3) Test suite with normal flags (independent of the sanitized build), run by mayhem/test.sh.
TS="$B/test"; rm -rf "$TS"; mkdir -p "$TS"
# shellcheck disable=SC2206
TFLAGS=(-std=c++17 -O1 $COVERAGE_FLAGS -w "${INCS[@]}" "${DEFS[@]}")
compile "$TS" "${TFLAGS[@]}" -- "${PB_SRCS[@]}" "${LIB_SRCS[@]}" "${HW_SRCS[@]}" \
  mayhem/harnesses/unpinned_host_mem.cpp "${TEST_SRCS[@]}"
mapfile -t A < <(objs "$TS" "${PB_SRCS[@]}" "${LIB_SRCS[@]}" mayhem/harnesses/unpinned_host_mem.cpp)
rm -f "$TS/liboneflow_subset.a"; ar rcs "$TS/liboneflow_subset.a" "${A[@]}"
mapfile -t HWO < <(objs "$TS" "${HW_SRCS[@]}")
mapfile -t TO < <(objs "$TS" "${TEST_SRCS[@]}")
# shellcheck disable=SC2086
$CXX $COVERAGE_FLAGS -o "$B/oneflow_parser_tests" "${TO[@]}" "${HWO[@]}" \
  -Wl,--start-group "$TS/liboneflow_subset.a" -Wl,--end-group -lgtest_main -lgtest "${LIBS[@]}"
echo "built: ${TARGETS[*]} and $B/oneflow_parser_tests"

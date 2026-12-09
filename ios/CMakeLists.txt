# Build libchiaki (lõi C) thành thư viện tĩnh cho iOS.
# Dùng: cmake -S ios -B build/ios-chiaki -G Xcode ... (xem scripts/build-libchiaki.sh)
cmake_minimum_required(VERSION 3.22)
project(chiaki-ios C)

set(CHIAKI_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/..")
set(CHIAKI_IOS_DEPS "" CACHE PATH "Prefix chứa include/ và lib/ của openssl, curl, opus, libevent, json-c, miniupnpc")
set(CMAKE_C_STANDARD 11)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(CHIAKI_LIB_ENABLE_OPUS 1)
set(CHIAKI_LIB_ENABLE_PI_DECODER 0)
set(CHIAKI_LIB_ENABLE_FFMPEG_DECODER 0)
configure_file("${CHIAKI_ROOT}/lib/config.h.in" "${CMAKE_CURRENT_BINARY_DIR}/gen/chiaki/config.h")

# ---- protobuf (nanopb) -> takion.pb.c ----
find_program(PROTOC protoc REQUIRED)
find_package(Python3 REQUIRED COMPONENTS Interpreter)
set(GEN "${CMAKE_CURRENT_BINARY_DIR}/gen")
file(MAKE_DIRECTORY "${GEN}")
add_custom_command(
	OUTPUT "${GEN}/takion.pb" "${GEN}/takion.pb.c" "${GEN}/takion.pb.h"
	COMMAND "${PROTOC}" "-o${GEN}/takion.pb" "${CHIAKI_ROOT}/lib/protobuf/takion.proto" "-I${CHIAKI_ROOT}/lib/protobuf"
	COMMAND ${CMAKE_COMMAND} -E env "PATH=$ENV{PATH}" "${Python3_EXECUTABLE}"
		"${CHIAKI_ROOT}/third-party/nanopb/generator/nanopb_generator.py" -D "${GEN}" "${GEN}/takion.pb"
	DEPENDS "${CHIAKI_ROOT}/lib/protobuf/takion.proto")
# Target riêng để Xcode luôn sinh takion.pb.c TRƯỚC khi biên dịch libchiaki
add_custom_target(chiaki-pb DEPENDS "${GEN}/takion.pb.c" "${GEN}/takion.pb.h")

# ---- nanopb / jerasure / gf-complete ----
set(TP "${CHIAKI_ROOT}/third-party")
set(THIRD_PARTY_SRC
	${TP}/nanopb/pb_common.c ${TP}/nanopb/pb_decode.c ${TP}/nanopb/pb_encode.c
	${TP}/gf-complete/src/gf.c ${TP}/gf-complete/src/gf_wgen.c ${TP}/gf-complete/src/gf_w4.c
	${TP}/gf-complete/src/gf_w8.c ${TP}/gf-complete/src/gf_w16.c ${TP}/gf-complete/src/gf_w32.c
	${TP}/gf-complete/src/gf_w64.c ${TP}/gf-complete/src/gf_w128.c ${TP}/gf-complete/src/gf_rand.c
	${TP}/gf-complete/src/gf_general.c ${TP}/gf-complete/src/gf_cpu.c
	${TP}/jerasure/src/galois.c ${TP}/jerasure/src/jerasure.c ${TP}/jerasure/src/reed_sol.c
	${TP}/jerasure/src/cauchy.c ${TP}/jerasure/src/liberation.c)

file(GLOB CHIAKI_SRC "${CHIAKI_ROOT}/lib/src/*.c" "${CHIAKI_ROOT}/lib/src/remote/*.c")
list(FILTER CHIAKI_SRC EXCLUDE REGEX "(ffmpegdecoder|pidecoder|holepunch-test)\\.c$")

set_source_files_properties("${GEN}/takion.pb.c" "${GEN}/takion.pb.h" PROPERTIES GENERATED TRUE)
add_library(chiaki STATIC ${CHIAKI_SRC} ${THIRD_PARTY_SRC} "${GEN}/takion.pb.c"
	"${CHIAKI_ROOT}/ios/Bridge/ChiakiShim.c")

add_dependencies(chiaki chiaki-pb)
target_include_directories(chiaki PUBLIC
	"${CHIAKI_ROOT}/lib/include" "${GEN}" "${CHIAKI_ROOT}/ios/Bridge")
target_include_directories(chiaki PRIVATE
	"${CHIAKI_ROOT}/lib/src" "${TP}/nanopb" "${TP}/jerasure/include" "${TP}/gf-complete/include"
	"${CHIAKI_IOS_DEPS}/include" "${CHIAKI_IOS_DEPS}/include/json-c")
target_compile_definitions(chiaki PRIVATE PB_C99_STATIC_ASSERT)
target_compile_options(chiaki PRIVATE -Wno-deprecated-declarations -Wno-unused-function)
set_target_properties(chiaki PROPERTIES ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/out")

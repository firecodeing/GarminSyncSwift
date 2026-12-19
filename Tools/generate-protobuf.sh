#!/bin/sh
# Regenerate the Swift protobuf bindings in Sources/GarminProtobuf/Generated
# from the proto subset in Protos/garmin.
#
# Requirements:
#   - protoc (libprotobuf compiler)
#   - protoc-gen-swift, built from apple/swift-protobuf at the version pinned
#     in Package.swift:
#       git clone --depth=1 --branch 1.43.0 https://github.com/apple/swift-protobuf.git
#       swift build -c release --product protoc-gen-swift --package-path swift-protobuf
#
# The generated files are committed to the repository; run this script and
# commit the result whenever Protos/garmin changes.

set -e

cd "$(dirname "$0")/.."

: "${PROTOC:=protoc}"
: "${PROTOC_GEN_SWIFT:=protoc-gen-swift}"

mkdir -p Sources/GarminProtobuf/Generated/garmin

"$PROTOC" \
    --plugin=protoc-gen-swift="$PROTOC_GEN_SWIFT" \
    --swift_opt=Visibility=Public \
    --swift_out=Sources/GarminProtobuf/Generated \
    --proto_path=Protos \
    Protos/garmin/*.proto

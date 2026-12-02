///|
#external
type Pointer

///|
extern "c" fn copy_input(data : Pointer, len : Int32) -> Bytes = "probe_copy_input"

///|
#borrow(value)
extern "c" fn copy_output(
  output : Pointer,
  len : Pointer,
  value : Bytes,
) -> Int32 = "probe_copy_output"

///|
extern "c" fn free_output(data : Pointer) = "probe_free_output"

///|
let mask : Byte = Bytes::from_array([0xA5])[0]

///|
#export_name("mbsdk_bytes_transform_impl")
pub fn transform(
  input : Pointer,
  len : UInt64,
  output : Pointer,
  output_len : Pointer,
) -> Int32 {
  if len > 2147483647UL {
    return 1
  }
  let input = copy_input(input, len.to_int())
  let transformed = Bytes::makei(input.length(), index => input[index] ^ mask)
  copy_output(output, output_len, transformed)
}

///|
#export_name("mbsdk_bytes_free_impl")
pub fn release(data : Pointer, _len : UInt64) -> Unit {
  free_output(data)
}

///|
#export_name("mbsdk_bytes_version_impl")
pub fn version() -> UInt32 {
  2U
}

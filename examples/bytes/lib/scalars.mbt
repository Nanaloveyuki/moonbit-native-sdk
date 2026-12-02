///|
extern "c" fn store_scalars(
  value_i32 : Int32,
  value_f32 : Float,
  value_u64 : UInt64,
  value_f64 : Double,
  value_u32 : UInt32,
  value_i64 : Int64,
  result_i32 : Pointer,
  result_f32 : Pointer,
  result_u64 : Pointer,
  result_f64 : Pointer,
  result_u32 : Pointer,
  result_i64 : Pointer,
) = "probe_store_scalars"

///|
#export_name("mbsdk_bytes_probe_scalars_impl")
pub fn probe_scalars(
  value_i32 : Int32,
  value_f32 : Float,
  value_u64 : UInt64,
  value_f64 : Double,
  value_u32 : UInt32,
  value_i64 : Int64,
  result_i32 : Pointer,
  result_f32 : Pointer,
  result_u64 : Pointer,
  result_f64 : Pointer,
  result_u32 : Pointer,
  result_i64 : Pointer,
) -> Int32 {
  store_scalars(
    value_i32, value_f32, value_u64, value_f64, value_u32, value_i64, result_i32,
    result_f32, result_u64, result_f64, result_u32, result_i64,
  )
  0
}

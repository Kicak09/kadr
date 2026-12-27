#ifndef KADR_SIMD_H
#define KADR_SIMD_H
typedef float simd_float2 __attribute__((ext_vector_type(2)));
typedef float simd_float3 __attribute__((ext_vector_type(3)));
typedef float simd_float4 __attribute__((ext_vector_type(4)));
typedef struct { simd_float3 columns[3]; } simd_float3x3;
#endif

#ifndef TGWV2_TEST_D3D12_ABI_C_H
#define TGWV2_TEST_D3D12_ABI_C_H

#ifdef __cplusplus
#include <cstddef>
extern "C" {
#else
#include <stddef.h>
#endif

int tgwv2_verify_d3d12_sdk_layout(const size_t* layout, size_t count);

#ifdef __cplusplus
}
#endif

#endif

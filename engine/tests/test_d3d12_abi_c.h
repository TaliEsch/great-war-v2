#ifndef TGWV2_TEST_D3D12_ABI_C_H
#define TGWV2_TEST_D3D12_ABI_C_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

int tgwv2_verify_d3d12_sdk_slots(const size_t* slots, size_t count);

#ifdef __cplusplus
}
#endif

#endif

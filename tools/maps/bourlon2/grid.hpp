// C ABI of grid.cpp, mirrored by GridArgs in models.py. Border cells must be closed.
#pragma once

#include <cstdint>

struct GridArgs {
    std::int32_t width;
    std::int32_t size;
    std::int32_t step;
    std::int32_t count;
    const unsigned char* weight;
    double* distance; // in: terminal costs or infinity; out: cost to the nearest terminal
    std::int32_t* next;
    const std::int32_t* starts;
};

extern "C" void search_grid(const GridArgs* args);

// Reverse grid search from every legal interaction sample. No game input.
#include "grid.hpp"

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <functional>
#include <numbers>
#include <queue>
#include <span>
#include <utility>
#include <vector>

namespace {

using Item = std::pair<double, std::ptrdiff_t>;
using Queue = std::priority_queue<Item, std::vector<Item>, std::greater<>>;

struct Grid {
    std::span<const unsigned char> weight;
    std::span<double> distance;
    std::span<std::int32_t> next;
    std::ptrdiff_t width;
    double straight;
    double diagonal;
};

template <typename T> T& cell(std::span<T> values, std::ptrdiff_t index) {
    return values[static_cast<std::size_t>(index)];
}

bool open(const Grid& grid, std::ptrdiff_t index) {
    return cell(grid.weight, index) != 0;
}

std::ptrdiff_t mark_needed(std::vector<bool>& needed, std::span<const std::int32_t> starts) {
    std::ptrdiff_t left = 0;
    for (const std::int32_t start : starts) {
        const auto index = static_cast<std::size_t>(start);
        if (!needed[index]) {
            ++left;
        }
        needed[index] = true;
    }
    return left;
}

Queue seed(const Grid& grid) {
    Queue queue;
    for (std::size_t index = 0; index < grid.weight.size(); ++index) {
        if (grid.weight[index] != 0 && std::isfinite(grid.distance[index])) {
            queue.emplace(grid.distance[index], static_cast<std::ptrdiff_t>(index));
        }
    }
    return queue;
}

struct Step {
    std::ptrdiff_t dx;
    std::ptrdiff_t dy;
};

bool passable(const Grid& grid, std::ptrdiff_t from, Step step) {
    return open(grid, from + step.dy + step.dx) && open(grid, from + step.dy) && open(grid, from + step.dx);
}

void relax_step(const Grid& grid, Queue& queue, const Item& item, Step step) {
    const auto [cost, from] = item;
    if (!passable(grid, from, step)) {
        return;
    }
    const std::ptrdiff_t to = from + step.dy + step.dx;
    const double length = (step.dx != 0 && step.dy != 0) ? grid.diagonal : grid.straight;
    const int weight = cell(grid.weight, from) + cell(grid.weight, to);
    const double alt = cost + (weight * length);
    if (alt < cell(grid.distance, to)) {
        cell(grid.distance, to) = alt;
        cell(grid.next, to) = static_cast<std::int32_t>(from);
        queue.emplace(alt, to);
    }
}

void relax(const Grid& grid, Queue& queue, const Item& item) {
    for (std::ptrdiff_t dy = -grid.width; dy <= grid.width; dy += grid.width) {
        for (std::ptrdiff_t dx = -1; dx <= 1; ++dx) {
            relax_step(grid, queue, item, {.dx = dx, .dy = dy});
        }
    }
}

} // namespace

extern "C" void search_grid(const GridArgs* args) {
    const auto size = static_cast<std::size_t>(args->size);
    const double straight = args->step * 0.5;
    const Grid grid{
        .weight = {args->weight, size},
        .distance = {args->distance, size},
        .next = {args->next, size},
        .width = args->width,
        .straight = straight,
        .diagonal = straight * std::numbers::sqrt2,
    };
    std::vector<bool> needed(size);
    std::ptrdiff_t left = mark_needed(needed, {args->starts, static_cast<std::size_t>(args->count)});
    Queue queue = seed(grid);
    while (!queue.empty()) {
        const auto [cost, from] = queue.top();
        queue.pop();
        if (cost != cell(grid.distance, from)) {
            continue;
        }
        if (needed[static_cast<std::size_t>(from)] && --left == 0) {
            break;
        }
        relax(grid, queue, {cost, from});
    }
}

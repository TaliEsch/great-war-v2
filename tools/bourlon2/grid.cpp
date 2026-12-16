// Reverse grid search from every legal interaction sample. No game input.
#include <cmath>
#include <functional>
#include <queue>
#include <utility>
#include <vector>

// Border cells must be closed. Initial d holds terminal costs or infinity.
extern "C" void search_grid(int n, int size, int step, const unsigned char *weight,
                            double *d, int *next, int count, const int *starts) {
    using Item = std::pair<double,int>;
    std::priority_queue<Item,std::vector<Item>,std::greater<Item>> q;
    std::vector<bool> needed(size);
    int left=0;
    for (int i=0;i<count;++i) {
        if (!needed[starts[i]]) ++left;
        needed[starts[i]]=true;
    }
    for (int i=0;i<size;++i)
        if (weight[i] && std::isfinite(d[i])) q.emplace(d[i],i);
    const double straight=step*0.5, diagonal=straight*std::sqrt(2.);
    while (!q.empty()) {
        const auto [cost,i]=q.top(); q.pop();
        if (cost!=d[i]) continue;
        if (needed[i] && !--left) break;
        for (int dy=-n;dy<=n;dy+=n) for (int dx=-1;dx<=1;++dx) {
            const int j=i+dy+dx;
            if (!weight[j] || !weight[i+dy] || !weight[i+dx] || d[j]<=cost) continue;
            const double alt=cost+(weight[i]+weight[j])*(dx && dy ? diagonal : straight);
            if (alt<d[j]) {
                d[j]=alt; next[j]=i;
                q.emplace(alt,j);
            }
        }
    }
}

// Complexity control: deeper nesting and more branches than ruff's limits allow.
namespace tgwv2::control {

int tangled(int a, int b, int c, int d) {
    int result = 0;
    if (a > 0) {
        if (b > 0) {
            if (c > 0) {
                if (d > 0) {
                    if (a > b) {
                        result += 1;
                    } else if (b > c) {
                        result += 2;
                    } else if (c > d) {
                        result += 3;
                    } else {
                        result += 4;
                    }
                }
            }
        }
    }
    for (int i = 0; i < a; ++i) {
        if (i % 2 == 0 && b > 1) {
            result += i;
        } else if (i % 3 == 0 || c > 1) {
            result -= i;
        }
    }
    return result;
}

} // namespace tgwv2::control

#pragma once

#include <cmath>

namespace hc_spatial {
inline bool IsValidQuery(float x, float z, float radius) noexcept {
    return std::isfinite(x) && std::isfinite(z) && std::isfinite(radius)
        && radius >= 0.0f && radius <= 100000.0f;
}
} // namespace hc_spatial

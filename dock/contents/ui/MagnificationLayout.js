.pragma library

function maximumSideExpansion(baseExtent, radius, maximum) {
    const halfTileAngle = Math.min(Math.PI / 2, Math.PI * baseExtent / (4 * radius));
    return baseExtent * (maximum - 1) / (2 * Math.sin(halfTileAngle));
}

function sampleIcons(centers, sample, baseExtent, radius, maximum) {
    const strength = Math.max(0, Math.min(1, sample.y));
    if (!centers.length || strength === 0 || maximum <= 1.0) {
        return {
            atRest: true,
            centers: centers,
            extents: centers.map(() => baseExtent)
        };
    }

    const halfExtent = baseExtent / 2;
    const leftEdge = centers[0] - halfExtent;
    const rightEdge = centers[centers.length - 1] + halfExtent;
    const focus = Math.max(leftEdge, Math.min(rightEdge, sample.x));
    const travel = strength * maximumSideExpansion(baseExtent, radius, maximum);
    const frequency = Math.PI / (2 * radius);
    function offsetAt(edge) {
        const distance = Math.max(-radius, Math.min(radius, edge - focus));
        return travel * Math.sin(distance * frequency);
    }

    // Warp each tile's edges on the same monotonic strip. The gaps and outer
    // edges then follow the same curve as the icons without a second layout pass.
    const positions = [];
    const extents = [];
    for (const center of centers) {
        const leftOffset = offsetAt(center - halfExtent);
        const rightOffset = offsetAt(center + halfExtent);
        positions.push(center + (leftOffset + rightOffset) / 2);
        extents.push(baseExtent + rightOffset - leftOffset);
    }

    return {atRest: false, centers: positions, extents: extents};
}

// Substep so the spring has the same response across refresh rates.
function stepSpring(position, velocity, target, elapsed, response, damping, epsilon) {
    const steps = Math.min(16, Math.max(1, Math.ceil(elapsed * response / 0.25)));
    const stepSeconds = elapsed / steps;
    const startingDistance = target - position;
    if (damping >= 1 && velocity * startingDistance < 0)
        velocity = 0;

    for (let step = 0; step < steps; ++step) {
        velocity += (response * response * (target - position)
            - 2.0 * damping * response * velocity) * stepSeconds;
        position += velocity * stepSeconds;
    }
    const crossedTarget = damping >= 1 && startingDistance * (target - position) <= 0;
    const settled = crossedTarget || (Math.abs(target - position) < epsilon
        && Math.abs(velocity) < epsilon * response * 2.0);
    return settled ? {position: target, velocity: 0, settled: true}
        : {position: position, velocity: velocity, settled: false};
}

// Animate a slot change independently of the live magnification geometry.
function slotValue(values, slot, fallback) {
    if (slot < 0 || slot > values.length - 1) return fallback;
    const left = Math.floor(slot);
    const fraction = slot - left;
    return fraction === 0 ? values[left]
        : values[left] + (values[left + 1] - values[left]) * fraction;
}

# Container rates

`ContainerRates.between(_:_:)` calculates network receive and transmit and block read and write rates in bytes per second from two `ContainerStats` samples. It uses the elapsed time between their capture dates and subtracts cumulative counters before converting the delta to `Double`.

Each rate is independently unavailable (`nil`) when either counter is missing or decreases, such as after a reset. All rates are unavailable when the elapsed time is nonpositive or non-finite; a rate is also unavailable if its result is non-finite. The calculation is local and makes no network requests.

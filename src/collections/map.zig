const std = @import("std");
const hash = std.hash;
const math = std.math;
const assert = std.debug.assert;
const Allocator = std.mem.Allocator;

const MAX_LOAD_PERCENTAGE = 80;

const MapError = error{
    CannotGrow,
    OutOfCapacity,
};

pub fn Entry(comptime K: type, comptime V: type) type {
    return struct {
        const Fingerprint = enum(u2) {
            free = 0,
            tombstone = 1,
            occupied = 2,
        };

        k: K,
        v: V,
        fingerprint: Fingerprint = .free,
    };
}

pub fn HashMap(comptime K: type, comptime V: type) type {
    return struct {
        size: usize = 0,
        capacity: usize = 0,
        min_capacity: usize = 8, // capacity of the initial grow
        entries: ?[*]MapEntry = null,
        allocator: Allocator,

        const Self = @This();
        const MapEntry = Entry(K, V);

        fn hashFirst(self: Self, key: K) usize {
            const h = hash.Wyhash.hash(0, std.mem.asBytes(&key));
            return @intCast(h % self.capacity);
        }

        fn hashSecond(self: Self, key: K) usize {
            const h = hash.Wyhash.hash(1, std.mem.asBytes(&key));
            const step: usize = @intCast(h % (self.capacity - 1)); // avoids 0
            return step + 1;
        }

        fn probe(self: Self, key: K, attempt: usize) usize {
            const h1 = self.hashFirst(key);
            const h2 = self.hashSecond(key);
            return (h1 + attempt * h2) % self.capacity;
        }

        pub fn init(allocator: Allocator) Self {
            return Self{
                .allocator = allocator,
            };
        }

        pub fn initWithCapacity(allocator: Allocator, capacity: usize) !Self {
            const entries = try allocator.alloc(MapEntry, capacity);

            for (entries) |*entry| {
                entry.fingerprint = .free;
            }

            return Self{
                .allocator = allocator,
                .capacity = capacity,
                .entries = entries.ptr,
            };
        }

        pub fn get(self: Self, key: K) ?V {
            if (self.getIndex(key)) |idx| {
                return self.entries.?[idx].v;
            }
            return null;
        }

        pub fn getIndex(self: Self, key: K) ?usize {
            if (self.size == 0) return null;

            const entries = self.entries.?;
            var attempt: usize = 0;
            while (attempt < self.capacity) {
                const index = self.probe(key, attempt);
                const entry = &entries[index];
                switch (entry.fingerprint) {
                    .free => return null,
                    .tombstone => {},
                    .occupied => {
                        if (std.meta.eql(entry.k, key)) {
                            return index;
                        }
                    }
                }

                attempt += 1;
            }

            return null;
        }

        pub fn contains(self: Self, key: K) bool {
            return self.getIndex(key) != null;
        }

        pub fn putAssumeCapacity(self: *Self, key: K, value: V) MapError!void {
            const entries = self.entries.?;
            var attempt: usize = 0;
            var first_available: ?usize = null;
            while (attempt < self.capacity) {
                const index = self.probe(key, attempt);
                const entry = &entries[index];

                switch (entry.fingerprint) {
                    .free => {
                        const insert_at = first_available orelse index;
                        entries[insert_at] = .{ .k = key, .v = value, .fingerprint = .occupied };
                        self.size += 1;
                        return;
                    },
                    .tombstone => {
                        // Remember first tombstone, but continue
                        if (first_available == null) first_available = index;
                    },
                    .occupied => {
                        if (std.meta.eql(entry.k, key)) {
                            entry.v = value;
                            return;
                        }
                    },
                }

                attempt += 1;
            }

            return MapError.OutOfCapacity;
        }

        pub fn put(self: *Self, key: K, value: V) !void {
            try self.growIfNeeded(1);
            self.putAssumeCapacity(key, value) catch unreachable;
        }

        pub fn deinit(self: *Self) void {
            if (self.entries == null) return;
            self.allocator.free(self.entries.?[0..self.capacity]);
            self.* = undefined;
        }

        pub fn ensureTotalCapacity(self: *Self, new_size: usize) !void {
            if (new_size > self.size) {
                try self.growIfNeeded(new_size - self.size);
            }
        }

        fn growIfNeeded(self: *Self, additional: usize) !void {
            const new_size = self.size + additional;
            const new_cap = try self.capacityForSize(new_size);

            if (self.capacity > new_cap) return;

            const new_entries = try self.allocator.alloc(MapEntry, new_cap);
            for (new_entries) |*e| {
                e.fingerprint = .free;
            }

            const old_entries = self.entries;
            const old_cap = self.capacity;

            self.entries = new_entries.ptr;
            self.capacity = new_cap;
            self.size = 0;

            if (old_entries) |entries| {
                for (0..old_cap) |i| {
                    const e = entries[i];
                    if (e.fingerprint == .occupied) {
                        try self.putAssumeCapacity(e.k, e.v);
                    }
                }
                self.allocator.free(entries[0..old_cap]);
            }
        }

        fn capacityForSize(self: Self, size: usize) MapError!usize {
            const needed = (size * 100 + MAX_LOAD_PERCENTAGE - 1) / MAX_LOAD_PERCENTAGE;
            if (self.capacity == 0) {
                return math.ceilPowerOfTwo(usize, @max(self.min_capacity, needed)) catch return MapError.CannotGrow;
            }
            return math.ceilPowerOfTwo(usize, @max(self.capacity * 2, needed)) catch return MapError.CannotGrow;
        }
    };
}

const testing = std.testing;

test "basic usage" {
    var map = HashMap(u32, u8).init(testing.allocator);
    defer map.deinit();

    try map.ensureTotalCapacity(20);

    const keys = [_]u32{ 1, 2, 3, 4, 5 };
    const values = [_]u8{ 'a', 'b', 'c', 'd', 'e' };

    for (keys, values) |k, v| {
        try map.put(k, v);
    }

    for (keys, values) |k, expected| {
        const actual = map.get(k).?;
        try testing.expectEqual(expected, actual);
    }
}

test "init with capacity" {
    var map = try HashMap(u32, u8).initWithCapacity(testing.allocator, 4);
    defer map.deinit();

    try testing.expectEqual(4, map.capacity);
}

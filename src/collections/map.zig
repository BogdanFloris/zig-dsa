const std = @import("std");
const hash = std.hash;
const Allocator = std.mem.Allocator;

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
        table: ?[*]Slot = null,
        allocator: Allocator,

        const Self = @This();
        const Slot = Entry(K, V);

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
            const table = try allocator.alloc(Slot, capacity);

            return Self {
                .allocator = allocator,
                .capacity = capacity,
                .table = table.ptr,
            };
        }

        pub fn deinit(self: *Self) void {
            if (self.table == null) return;
            self.allocator.free(self.table.?[0..self.capacity]);
            self.* = undefined;
        }
    };
}

const testing = std.testing;

test "basic usage" {
    var map = HashMap(u32, u32).init(testing.allocator);
    defer map.deinit();
}

test "init with capacity" {
    var map = try HashMap(u32, u32).initWithCapacity(testing.allocator, 4);
    defer map.deinit();
}

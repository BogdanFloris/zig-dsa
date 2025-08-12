const std = @import("std");
const Allocator = std.mem.Allocator;

const Size = u32;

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
        size: Size = 0,
        capacity: Size = 0,
        table: ?[*]Slot = null,
        allocator: Allocator,

        const Self = @This();
        const Slot = Entry(K, V);

        pub fn init(allocator: Allocator) Self {
            return Self{
                .allocator = allocator,
            };
        }

        pub fn initWithCapacity(allocator: Allocator, capacity: Size) !Self {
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

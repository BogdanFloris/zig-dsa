const std = @import("std");
const Allocator = std.mem.Allocator;

const INITIAL_SIZE = 16;

pub fn Entry(comptime K: type, comptime V: type) type {
    return struct {
        k: K,
        v: V,
    };
}

pub fn HashMap(comptime K: type, comptime V: type) type {
    return struct {
        len: usize,
        data: []InnerEntry,
        allocator: Allocator,

        const Self = @This();
        const InnerEntry = Entry(K, V);

        pub fn init(allocator: Allocator) !Self {
            const data = try allocator.alloc(InnerEntry, INITIAL_SIZE);
            return Self{
                .allocator = allocator,
                .len = INITIAL_SIZE,
                .data = data,
            };
        }

        pub fn deinit(self: *Self) void {
            self.allocator.free(self.data);
        }
    };
}

const testing = std.testing;

test "basic usage" {
    var map = try HashMap(u32, u32).init(testing.allocator);
    defer map.deinit();

    try testing.expectEqual(INITIAL_SIZE, map.len);
}

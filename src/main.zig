const std = @import("std");
const HashMap = @import("collections").HashMap;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const allocator = gpa.allocator();
    var map = try HashMap(u32, u32).initWithCapacity(allocator, 4);
    defer map.deinit();
    map.putAssumeCapacity(1, 1);
}

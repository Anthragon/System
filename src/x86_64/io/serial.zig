const std = @import("std");
const ports = @import("ports.zig");
const Writer = std.Io.Writer;

pub const com_port: [4]u16 = .{ 0x3F8, 0x2F8, 0x3E8, 0x2E8 };

var serial_ports: [2]Writer = .{
    .{ .buffer = &.{}, .end = 0, .vtable = &serial_writer_vtable },
    .{ .buffer = &.{}, .end = 0, .vtable = &serial_writer_vtable },
};
const serial_writer_vtable: std.Io.Writer.VTable = .{ .drain = serial_out };

pub fn init() !void {
    for (0..4) |i| {
        // Disabling device interrupts
        ports.outb(com_port[i] + 1, 0x00);

        // Set BAUD bit
        ports.outb(com_port[i] + 3, 0x80);

        ports.outb(com_port[i] + 0, 0x03);
        ports.outb(com_port[i] + 1, 0x00);

        // Setting line control register
        ports.outb(com_port[i] + 3, 0x03);

        // This set some things in the FIFO Control register:
        //   - the first bit enables FIFO buffers
        //   - the second bit clears the receive FIFO buffer
        //   - the third bit clears the transmit FIFO buffer
        //     - Those both bits will clear them by themselves after they cleared their FIFO buffer
        //   - the fourth bit is not used here
        //   - the fifth and sixth bit are reserved
        //   - the seventh and eigth bit sets the interrupt trigger level (which specifies how much data must be received in the FIFO receive buffer before triggering a Received Data Available Interrupt).
        //     We want this to be the maximum as we don't want any interrupts, so the least possible computation is wasted.
        ports.outb(com_port[i] + 2, 0xc7);

        // This sets some bits in the Modem Control Register.
        //   - the first bit controls the Data Terminal Ready pin
        //   - the second bit controls the Rquest to Send pin
        //   - the third bit us unused in PC implementations
        //   - the fourth bit controls a hardware pin which is used to enable the IRQ in PC implementations.
        //   - the fifth bit provides a local loopback feature for diagnostic testing of the UART
        //   - the sixth to eigth bytes are unused
        ports.outb(com_port[i] + 4, 0x0b);

        uart_putchar(@truncate(i), '\n');
    }
}

pub fn get_writer(port: u8) *std.Io.Writer {
    if (port > serial_ports.len) std.debug.panic("No UART port {}!", .{port});
    return &serial_ports[port];
}

fn serial_out(w: *std.Io.Writer, data: []const []const u8, splat: usize) !usize {
    const dev: u8 = brk: {
        const base = @intFromPtr(&serial_ports[0]);
        const end = @intFromPtr(&serial_ports[0]) + @sizeOf(Writer) * serial_ports.len;
        const ptr = @intFromPtr(w);
        if (ptr < base or ptr >= end) @panic("Invalid writer!");
        break :brk @intCast((ptr - base) / @sizeOf(Writer));
    };

    _ = splat;

    var count: usize = 0;
    for (data) |i| {
        uart_puts(dev, i);
        count += i.len;
    }

    return count;
}

inline fn is_buffer_empty(dev: u8) bool {
    return (ports.inb(com_port[dev] + 5) & 0x20) != 0;
}
pub inline fn uart_putchar(dev: u8, char: u8) void {
    while (!is_buffer_empty(dev)) {}
    ports.outb(com_port[dev], char);
}
pub inline fn uart_puts(dev: u8, str: []const u8) void {
    for (str) |char| uart_putchar(dev, char);
}

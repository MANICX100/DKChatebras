const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .windows,
        .abi = .gnu,
        .os_version_min = .{ .windows = .win7 },
    });
    const optimize = b.standardOptimizeOption(.{});

    const app_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize != .Debug,
        .single_threaded = false,
    });

    const exe = b.addExecutable(.{
        .name = "DKChatebras",
        .root_module = app_mod,
    });
    exe.subsystem = .Windows;
    exe.addWin32ResourceFile(.{
        .file = b.path("src/app.rc"),
    });
    exe.linkSystemLibrary("kernel32");
    exe.linkSystemLibrary("advapi32");
    exe.linkSystemLibrary("user32");
    exe.linkSystemLibrary("gdi32");

    b.installArtifact(exe);

    // Unit tests (runs on native Windows host with leak detection via std.testing.allocator)
    const test_mod = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = .Debug,
    });
    const unit_tests = b.addTest(.{
        .root_module = test_mod,
    });
    unit_tests.linkSystemLibrary("kernel32");
    unit_tests.linkSystemLibrary("user32");
    unit_tests.linkSystemLibrary("gdi32");

    const run_tests = b.addRunArtifact(unit_tests);
    const test_step = b.step("test", "Run Markdown, LaTeX, GFM table, JSON, and store tests");
    test_step.dependOn(&run_tests.step);

    // Benchmark runner (ReleaseFast)
    const bench_mod = b.createModule(.{
        .root_source_file = b.path("src/bench.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    const bench_exe = b.addExecutable(.{
        .name = "dkchatebras_bench",
        .root_module = bench_mod,
    });
    bench_exe.linkSystemLibrary("kernel32");
    bench_exe.linkSystemLibrary("user32");
    bench_exe.linkSystemLibrary("gdi32");

    const run_bench = b.addRunArtifact(bench_exe);
    const bench_step = b.step("bench", "Run Markdown parse + layout throughput benchmarks");
    bench_step.dependOn(&run_bench.step);
}

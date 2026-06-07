#run build();

LIVE_OUTPUT :: true;

build_box2d :: (debug: bool) -> bool {
    build_type := ifx debug then "Debug" else "Release";

    BOX2D_BUILD_PATH := "Box2d/build";
    make_directory_if_it_does_not_exist(BOX2D_BUILD_PATH, true);
    absolute_build_path := get_absolute_path(BOX2D_BUILD_PATH);
    print("Box2D build path: %\n", absolute_build_path);

    print("Configuring Box2D build (% mode)...\n", build_type);

    config_command: [..] string;
    array_add(*config_command,
        "cmake",
        "-B",
        absolute_build_path,
        "-DBOX2D_SAMPLES=OFF",
        "-DBOX2D_UNIT_TESTS=OFF",
        "-DBUILD_SHARED_LIBS=ON",
        tprint("-DCMAKE_BUILD_TYPE=%", build_type),
    );

    run_or_exit(config_command, working_directory = get_absolute_path("Box2d"));
    print("Done configuring Box2D.");
    print("Building Box2D (% mode)...", build_type);

    build_command: [..] string;
    array_add(*build_command, "cmake", "--build", absolute_build_path);
    if OS == .WINDOWS {
        array_add(*build_command, tprint("--config=%", build_type));
    }
    run_or_exit(build_command, working_directory = get_absolute_path("Box2d"));

    #if OS == .LINUX {
        if !install_box2d_linux_lib(absolute_build_path, debug) {
            return false;
        }
    }

    print("Done building Box2D.\n");
    return true;
}

install_box2d_linux_lib :: (build_path: string, debug: bool) -> bool {
    LINUX_BIN_DIR := "linux/bin";
    make_directory_if_it_does_not_exist(LINUX_BIN_DIR, true);

    dest := tprint(ifx debug then "%/libbox2d.so" else "%/libbox2dd.so", LINUX_BIN_DIR);

    if file_exists(dest) {
        if !file_delete(dest) {
            log_error("Failed to delete old \"%\"", dest);
            return false;
        }
    }

    lib_name := ifx debug then "libbox2dd" else "libbox2d";
    for candidate: string.[
        tprint("%/bin/%.so", build_path, lib_name),
        tprint("%/bin/%.so.0", build_path, lib_name),
    ] {
        if file_exists(candidate) {
            if !copy_file(candidate, dest) {
                log_error("Failed to copy \"%\" to \"%\"", candidate, dest);
                return false;
            }
            print("Installed Box2D library to %\n", get_absolute_path(dest));
            return true;
        }
    }

    log_error("Could not find %.so in \"%/bin\"", lib_name, build_path);
    return false;
}

build :: () {
    set_build_options_dc(.{do_output=false});
    options := get_build_options();
    args := options.compile_time_command_line;
    debug := array_find(args, "-debug");

    if !build_box2d(debug) {
        compiler_set_workspace_status(.FAILED);
        return;
    }

    if !gen_bindings() {
        compiler_set_workspace_status(.FAILED);
        return;
    }
}

gen_bindings :: () -> bool {
    output_filename: string;
    opts: Generate_Bindings_Options;

    #if OS == .LINUX {
        output_filename = "linux/linux.jai";
        FOOTER :: #string EOF
libbox2d :: #library "bin/libbox2d";
EOF;
        opts.footer = FOOTER;
        opts.generate_library_declarations = false;
        opts.generate_compile_time_struct_checks = false;
        array_add(*opts.library_search_paths, get_absolute_path("linux/bin"));
        array_add(*opts.library_search_paths, get_absolute_path("Box2d/build/src"));
        array_add(*opts.libraries, .{filename="libbox2d.so"});
        array_add(*opts.include_paths, "Box2d/include");
        array_add(*opts.source_files, "Box2d/include/box2d/box2d.h");
        array_add(*opts.source_files, "Box2d/include/box2d/math_functions.h");
    } else {
        assert(false, "Box2D bindings are not supported on this platform");
    }

    return generate_bindings(opts, output_filename);
}

#scope_file

#import "Compiler";
#import "Bindings_Generator";
#import "File";
#import "File_Utilities";
#import "Basic";
#import "Process";

run_or_exit :: (command: [] string, working_directory: string) {
    // Enable this to see the commands being executed.
    // print("Executing command \"%\" in directory \"%\"\n", join(..command, separator = " "), working_directory);

    result, output_string, error_string := run_command(..command, working_directory = working_directory, capture_and_return_output = true, print_captured_output = LIVE_OUTPUT);
    defer {
        free(output_string);
        free(error_string);
    }
    if result.exit_code != 0 {
        log_error("Could not run command \"%\" in directory \"%\". Exit code: %\nError:\n%", get_quoted_command_string(command), working_directory, result.exit_code, error_string);
        exit(1);
    }
}

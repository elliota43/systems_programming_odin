package main

import "core:flags"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:time"


// I highly recommend reading through the core:flags package documentation:
// https://pkg.odin-lang.org/core/flags/#write_usage

Options :: struct {
	all:  bool `args:"name=a" usage:"Do not ignore entries starting with ."`,
	long: bool `args:"name=l" usage:"Use a long listing format"`,
}

main :: proc() {
	opts: Options

	style: flags.Parsing_Style = .Odin

	err := flags.parse(&opts, os.args, style)

	all_args := os.args[1:]
	target_dirs := make([dynamic]string)
	defer delete(target_dirs)

	for arg in all_args {
		if len(arg) > 0 && arg[0] != '-' {
			append(&target_dirs, arg)
		}
	}

	if len(target_dirs) == 0 {
		append(&target_dirs, ".")
	}


	if err != nil {
		exe_name := filepath.base(os.args[0])
		custom_intro := fmt.tprintf(
			"A simple ls clone in Odin.\nUsage: %s [options] [directories...]\n\n",
			exe_name,
		)

		stdout := os.to_stream(os.stdout)
		stderr := os.to_stream(os.stderr)

		if _, is_help := err.(flags.Help_Request); is_help {
			fmt.print(custom_intro)
			flags.write_usage(stdout, Options)
			os.exit(0)
		}

		fmt.eprint(custom_intro)
		fmt.eprintfln("Error: %v\n", err)
		flags.write_usage(stderr, Options)
		os.exit(1)
	}


	for dir_path in target_dirs {
		if len(target_dirs) > 1 {
			fmt.printfln("%s:", dir_path)
		}

		list_directory(dir_path, opts)
		if len(target_dirs) > 1 {
			fmt.println()
		}
	}

}

list_directory :: proc(dir_path: string, opts: Options) {
	dir_handle, err := os.open(dir_path)
	if err != nil {
		fmt.eprintfln("ls: cannot access '%s': %v", dir_path, err)
		return
	}

	defer os.close(dir_handle)

	// https://github.com/odin-lang/Odin/blob/8afac0f32f3024ae0c19026a86fd60d465e149ae/core/os/dir.odin#L14
	// We could use the read_directory procedure as well, but I like this slightly more
	// explicit read_directory_iterator family of functions, which just acts as a light
	// wrapper around the OS-specific implementation for whatever target architecture you build for.
	it := os.read_directory_iterator_create(dir_handle)
	defer os.read_directory_iterator_destroy(&it)

	for info in os.read_directory_iterator(&it) {
		_ = os.read_directory_iterator_error(&it) or_break

		// -a flag
		if !opts.all && strings.has_prefix(info.name, ".") {
			continue
		}

		if opts.long {
			perms := format_permissions(info)
			size_str := format_size(info.size)
			time_str := format_time(info.modification_time)
			fmt.printfln("%s %6s  %16s  %s", string(perms[:]), size_str, time_str, info.name)
		} else {
			fmt.printfln("%s", info.name)
		}

		// https://pkg.odin-lang.org/core/fmt/#tprintf
		// tprintf allocates memory with context.temp_allocator
		// (we call tprintf in format_size & format_time).
		free_all(context.temp_allocator)
	}

	if path, it_err := os.read_directory_iterator_error(&it); it_err != nil {
		fmt.eprintfln("Iteration halted with error at %s: %s", path, it_err)
	}
}

format_permissions :: proc(info: os.File_Info) -> [10]byte {
	mode: u32 = transmute(u32)info.mode
	perms: [10]byte
	perms[0] = info.type == .Directory ? 'd' : '-'


	perms[1] = (mode & 0o400) != 0 ? 'r' : '-'
	perms[2] = (mode & 0o200) != 0 ? 'w' : '-'
	perms[3] = (mode & 0o100) != 0 ? 'x' : '-'

	perms[4] = (mode & 0o040) != 0 ? 'r' : '-'
	perms[5] = (mode & 0o020) != 0 ? 'w' : '-'
	perms[6] = (mode & 0o010) != 0 ? 'x' : '-'

	perms[7] = (mode & 0o004) != 0 ? 'r' : '-'
	perms[8] = (mode & 0o002) != 0 ? 'w' : '-'
	perms[9] = (mode & 0o001) != 0 ? 'x' : '-'

	return perms
}

format_size :: proc(size: i64) -> string {
	kb := f64(size) / 1024.0
	mb := kb / 1024.0
	gb := mb / 1024.0

	if gb >= 1.0 {
		return fmt.tprintf("%.1fG", gb)
	} else if mb >= 1.0 {
		return fmt.tprintf("%.1fM", mb)
	} else if kb >= 1.0 {
		return fmt.tprintf("%.1fK", kb)
	} else {
		return fmt.tprintf("%dB", size)
	}
}

format_time :: proc(t: time.Time) -> string {
	year, month, day := time.date(t)
	hour, min, _ := time.clock(t)
	return fmt.tprintf("%04d-%02d-%02d %02d:%02d", year, int(month), day, hour, min)
}

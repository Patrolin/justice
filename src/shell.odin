package main
import "base:runtime"
import "core:fmt"
import "core:os"
import "core:strings"
import win "core:sys/windows"

// get command line args
get_command_line_args :: proc(allocator := context.temp_allocator) -> []string {
  when ODIN_OS == .Windows {
    // get command line string
    command_linew := ([^]u16)(win.GetCommandLineW())
    end := 0
    for command_linew[end] != 0 {
      end += 1
    }
    command_line, command_line_err := win.utf16_to_utf8(command_linew[:end], allocator)
    assert(command_line_err == nil)
    // split into null-separated string
    args_sb, args_str_err := strings.builder_make(allocator)
    assert(args_str_err == nil)
    {
      i, j := 0, 0
      for j < len(command_line) {
        switch command_line[j] {
        case '"':
          j += 1
          k := j
          for k < len(command_line) && command_line[k] != '"' {
            k += 1
          }
          fmt.sbprint(&args_sb, command_line[j:k])
          append_elem(&args_sb.buf, byte(0))
          i = k + 1
          j = i
        case ' ':
          if command_line[i] == '-' && command_line[j - 1] == ':' {
            fmt.sbprint(&args_sb, command_line[i:j])
            j += 1
            i = j
          } else {
            if j > i {
              fmt.sbprint(&args_sb, command_line[i:j])
              append_elem(&args_sb.buf, byte(0))
            }
            j += 1
            i = j
          }
        case:
          j += 1
        }
      }
      if i < len(command_line) {
        fmt.sbprint(&args_sb, command_line[i:])
      }
    }
    args_str := string(args_sb.buf[:])
    // split into array
    args, args_err := make([dynamic]string, allocator)
    assert(args_err == nil)
    {
      i := 0
      for j in 0 ..< len(args_str) {
        if args_str[j] == 0 {
          append(&args, args_str[i:j])
          i = j + 1
        }
      }
      append(&args, args_str[i:])
    }
    return args[:]
  } else {
    return os.args
  }
}

// get shell type
ShellType :: enum {
  Powershell1,
  Powershell2,
  Sh,
}
@(private = "file")
_can_create_shell :: proc(command: []string) -> bool {
  _, process_create_err := os.process_start({command = command})
  return process_create_err == nil
}
get_shell_type :: proc() -> ShellType {
  when ODIN_OS == .Windows {
    if _can_create_shell([]string{"pwsh", "-v"}) {
      return .Powershell2
    }
    return .Powershell1
  } else {
    return .Sh
  }
}

// execute command
@(private = "file")
_build_environment_block :: proc(environment: []string, allocator: runtime.Allocator) -> string {
  builder := strings.builder_make(allocator)
  loop: #reverse for kv, cur_idx in environment {
    eq_idx := strings.index_byte(kv, '=')
    assert(eq_idx >= 0, "Malformed environment string. Expected '=' to separate keys and values")
    key := kv[:eq_idx]
    for old_kv in environment[cur_idx + 1:] {
      old_key := old_kv[:strings.index_byte(old_kv, '=')]
      if key == old_key {
        continue loop
      }
    }
    strings.write_string(&builder, kv)
    strings.write_byte(&builder, 0)
  }
  // Note(flysand): In addition to the NUL-terminator for each string, the
  // environment block itself is NUL-terminated.
  strings.write_byte(&builder, 0)
  return strings.to_string(builder)
}

@(require_results)
execute_command :: proc(command: string, is_optional: bool, data: ^InterpreterData) -> int {
  env: [dynamic]string
  for key, variable in data.variables {
    if key[0] == '$' {
      append(&env, fmt.tprintf("%v=%v", key[1:], variable.value))
    }
  }
  full_command: []string
  switch data.terminal {
  case .Powershell1:
    full_command = []string{"powershell", "-Command", command}
  case .Powershell2:
    full_command = []string{"pwsh", "-c", command}
  case .Sh:
    full_command = []string{"sh", "-c", command}
  }
  process, process_create_err := os.process_start({
    command     = full_command,
    stdout      = os.stdout,
    stderr      = os.stderr,
    env         = env[:],
    working_dir = data.working_directory,
  })
  if !is_optional {
    fmt.assertf(process_create_err == nil, "create_process_err: %v", process_create_err)
  }
  state, process_wait_err := os.process_wait(process)
  if !is_optional {
    fmt.assertf(process_wait_err == nil, "process_wait_err: %v", process_wait_err)
  }
  return state.exit_code
}

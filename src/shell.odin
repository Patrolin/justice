package main
import "base:runtime"
import "core:fmt"
import "core:os"
import "core:strings"
import "lib"

// get command line args
get_command_line_args :: proc(allocator := context.temp_allocator) -> []string {
  when ODIN_OS == .Windows {
    return win_get_command_line_args(allocator)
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
execute_command :: proc(node: ^lib.ASTNode, command: string, is_optional: bool, data: ^InterpreterData) -> int {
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
    directory_does_not_exist := false
    #partial switch err in process_create_err {
    case os.General_Error:
      directory_does_not_exist = err == .Not_Exist
    case os.Platform_Error:
      when ODIN_OS == .Windows {
        directory_does_not_exist = err == .DIRECTORY
      } else {
        directory_does_not_exist = err == .ENOTDIR || err == .ENOENT
      }
    }
    if directory_does_not_exist {
      report_error("%v: Directory does not exist: %v", get_location_of(node), data.working_directory)
    }
    fmt.assertf(process_create_err == nil, "create_process_err: %v", process_create_err)
  }
  state, process_wait_err := os.process_wait(process)
  if !is_optional {
    fmt.assertf(process_wait_err == nil, "process_wait_err: %v", process_wait_err)
  }
  return state.exit_code
}

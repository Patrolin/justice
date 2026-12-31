package main
import "core:fmt"
import "core:os"
import "lib"

// get command line args
shell_getCommandLineArgs :: proc(allocator := context.temp_allocator) -> []string {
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
shell_getType :: proc() -> ShellType {
  shell_commandSucceeds :: proc(command: ..string) -> bool {
    _, process_create_err := os.process_start({command = command})
    return process_create_err == nil
  }
  when ODIN_OS == .Windows {
    if shell_commandSucceeds("pwsh", "-v") {
      return .Powershell2
    }
    return .Powershell1
  } else {
    return .Sh
  }
}

// execute command
@(require_results)
shell_execute :: proc(node: ^lib.ASTNode, command: string, is_optional: bool, data: ^InterpreterData) -> (exit_code: int) {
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

package main
import "core:fmt"
import "core:os"
import "core:strings"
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
shell_execute :: proc(
  node: ^lib.ASTNode,
  command: string,
  is_optional: bool,
  supress_stderr: bool,
  data: ^InterpreterData,
) -> (
  exit_code: int,
) {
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
    stderr      = supress_stderr ? nil : os.stderr,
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

// parse strings
parseString_keepEscapes :: proc(src: string, i: int) -> (string, int) {
  i := i
  sb: strings.Builder
  start_char := src[i]
  assert(start_char == '\'')
  // NOTE: Windows semantics: '' strings keep every character, ' are escaped as two ' chars
  j := i + 1
  for j < len(src) {
    char := src[j]
    if char != '\'' {
      append_elem(&sb.buf, char)
      j += 1
      continue
    }
    if j + 1 < len(src) && src[j + 1] == '\'' {
      append_elem(&sb.buf, '\'')
      j += 2
      continue
    }
    break
  }
  return strings.to_string(sb), min(j + 1, len(src))
}
parseString_evalEscapes :: proc(src: string, i: int) -> (string, int) {
  i := i
  sb: strings.Builder
  start_char := src[i]
  assert(start_char == '"')
  i += 1
  j := i
  for j < len(src) {
    char := src[j]
    if char == '\\' {
      fmt.sbprint(&sb, src[i:j])
      if j + 1 < len(src) {
        next_char := src[j + 1]
        switch next_char {
        case 't':
          fmt.sbprint(&sb, '\t')
        case 'n':
          fmt.sbprint(&sb, '\n')
        case 'v':
          fmt.sbprint(&sb, '\v')
        case 'f':
          fmt.sbprint(&sb, '\f')
        case 'r':
          fmt.sbprint(&sb, '\r')
        case:
          append_elem(&sb.buf, next_char)
        }
        j += 2
      } else {
        fmt.sbprint(&sb, "\\\\")
        j += 1
      }
      i = j
      continue
    } else if char != start_char {
      j += 1
      continue
    }
    break
  }
  fmt.sbprint(&sb, src[i:j])
  return strings.to_string(sb), min(j + 1, len(src))
}

// escape strings
shell_getNewline :: proc() -> string {
  when ODIN_OS == .Windows {
    return "\r\n"
  } else when ODIN_OS == .Darwin {
    return "\r"
  } else {
    return "\n"
  }
}
shell_getEscapeChar :: #force_inline proc() -> rune {
  when ODIN_OS == .Windows {
    return '`'
  } else {
    return '\\'
  }
}
shell_getSingleQuoteEscape :: proc() -> string {
  when ODIN_OS == .Windows {
    return "'"
  } else {
    return "'\\'" // who designed this...
  }
}
shell_escapeForDoubleQuoteString :: proc(sb: ^strings.Builder, value: string) {
  escape_char := shell_getEscapeChar()
  for char_u32 in value {
    // NOTE: "`cmd`" means "$(cmd)" on Linux, so we always escape `
    if char_u32 == '"' || char_u32 == '`' || char_u32 == escape_char {fmt.sbprint(sb, escape_char)}
    fmt.sbprint(sb, char_u32)
  }
}
shell_escapeForSingleQuoteString :: proc(sb: ^strings.Builder, value: string) {
  escape := shell_getSingleQuoteEscape()
  for char_u32 in value {
    if char_u32 == '\'' {fmt.sbprint(sb, escape)}
    fmt.sbprint(sb, char_u32)
  }
}
shell_escapeForMultilineCommand :: proc(sb: ^strings.Builder, command: string, terminal: ShellType) {
  escape_char := shell_getEscapeChar()
  newline := shell_getNewline()
  quote_char := byte(0)
  for i := 0; i < len(command); i += 1 {
    c := command[i]
    switch c {
    case '"', '\'':
      quote_char = quote_char == 0 ? c : 0
    case '`':
      when ODIN_OS == .Windows {
        if quote_char == '"' && i + 1 < len(command) {
          append_elem(&sb.buf, c)
          append_elem(&sb.buf, command[i + 1])
          i += 1
          continue
        }
      }
    case '\\':
      when ODIN_OS == .Windows {
        if quote_char == '\'' && i + 1 < len(command) {
          append_elem(&sb.buf, c)
          append_elem(&sb.buf, command[i + 1])
          i += 1
          continue
        }
      } else {
        if quote_char == '"' && i + 1 < len(command) {
          append_elem(&sb.buf, c)
          append_elem(&sb.buf, command[i + 1])
          i += 1
          continue
        }
      }
    case '\r':
      if quote_char == 0 {
        if i + 1 < len(command) && command[i + 1] == '\n' {
          // Windows
          fmt.sbprintf(sb, " %v%v", escape_char, newline)
          i += 1
          continue
        } else {
          // Mac
          fmt.sbprintf(sb, " %v%v", escape_char, newline)
          continue
        }
      }
    case '\n':
      // Unix
      if quote_char == 0 {
        fmt.sbprintf(sb, " %v%v", escape_char, newline)
        continue
      }
    }
    append_elem(&sb.buf, c)
  }
}

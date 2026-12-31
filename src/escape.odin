package main
import "core:fmt"
import "core:strings"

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
    if char == '\'' {
      if j + 1 < len(src) && src[j + 1] == '\'' {
        append_elem(&sb.buf, '\'')
        j += 2
        continue
      }
      break
    }
    append_elem(&sb.buf, char)
    j += 1
  }
  return strings.to_string(sb), min(j + 1, len(src))
}
parseString_evalEscapes :: proc(src: string, i: int) -> (string, int) {
  i := i
  sb: strings.Builder
  start_char := src[i]
  assert(start_char == '"')
  j := i + 1
  i = i + 1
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
        i = j + 2
        j = j + 2
        continue
      } else {
        fmt.sbprint(&sb, "\\\\")
      }
    } else if char == start_char {
      break
    }
    j += 1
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

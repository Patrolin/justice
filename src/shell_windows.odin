package main
import "core:fmt"
import "core:strings"
import win "core:sys/windows"
import "lib"

win_get_command_line_args :: proc(allocator := context.temp_allocator) -> []string {
  when ODIN_OS == .Windows {
    // get command line string - NOTE: `foo"bar"zoo` comes preparsed as `foobarzoo`
    command_linew := ([^]u16)(win.GetCommandLineW())
    end := 0
    for command_linew[end] != 0 {
      end += 1
    }
    command_line, command_line_err := win.utf16_to_utf8(command_linew[:end], allocator)
    assert(command_line_err == nil)
    //fmt.printfln("command_line: %v", command_line)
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
        append_elem(&args_sb.buf, byte(0))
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
          arg := args_str[i:j]
          if len(arg) != 0 && lib.index_ascii_char(arg, 0, ' ') != len(arg) {
            sb := strings.builder_make(allocator)
            fmt.sbprint(&sb, '"')
            escape_shell_characters_for_double_quoted_string(&sb, arg)
            fmt.sbprint(&sb, '"')
            append(&args, strings.to_string(sb))
          } else {
            append(&args, arg)
          }
          i = j + 1
        }
      }
    }
    //fmt.printfln("args: %v", args)
    return args[:]
  } else {
    return os.args
  }
}

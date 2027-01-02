// odin run src -out:ice-debug.exe -- release
// odin build src -out:ice-debug.exe -define:VERSION=debug
package main
import "base:intrinsics"
import "core:fmt"
import "core:os"
import "core:strings"
import "lib"

VERSION :: #config(VERSION, "vDebug")
IS_DEBUG_VERSION :: VERSION == "vDebug"

// parser
TokenType :: enum {
  None,
  // binary ops
  Newline,
  Runnable,
  DeclareConstant,
  DeclareAssign,
  PlusAssign,
  MinusAssign,
  ConcatArgsAssign,
  IfStatement,
  BitAnd,
  BitOr,
  ConcatArgs,
  Plus,
  Minus,
  LogicalAnd,
  LogicalOr,
  // values
  Int,
  String,
  StringArg,
  Name,
  Command,
  OptionalCommand,
  OptionalSupressedCommand,
  // brackets
  LeftBracket,
  RightBracket,
  // unary ops
  LogicalNot,
  // ignore
  Whitespace,
  SingleLineComment,
  MultiLineComment,
}
RUNNABLE_CHARS :: "$-:0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz"
when ODIN_OS == .Windows {
  VARIABLE_CHARS :: "$:0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz"
} else {
  VARIABLE_CHARS :: "$0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz"
}
VARIABLE_CONTINUE_CHARS :: VARIABLE_CHARS[1:]
parse_int :: proc(src: string, i: int) -> (i64, int) {
  value: i64
  negative := false
  j := i
  if j < len(src) && src[j] == '-' {
    negative = true
    j += 1
  }
  for j < len(src) && src[j] >= '0' && src[j] <= '9' {
    digit := i64(src[j] - '0')
    value = value * 10 + digit
    j += 1
  }
  if negative {
    if j == i + 1 {return 0, i}
    return -value, j
  } else {
    return value, j
  }
}
parent_node_is_expression :: proc(parent_node: ^lib.ASTNode) -> bool {
  //fmt.printfln("parent_node: %v", parent_node)
  if parent_node == nil {return false}
  #partial switch TokenType(parent_node.type) {
  case .DeclareConstant,
       .DeclareAssign,
       .PlusAssign,
       .MinusAssign,
       .ConcatArgsAssign,
       .BitAnd,
       .BitOr,
       .ConcatArgs,
       .Plus,
       .Minus,
       .LogicalAnd,
       .LogicalOr,
       .LogicalNot,
       .LeftBracket:
    return true
  case:
    return false
  }
}
parse_ice :: proc(
  parser: ^lib.TreeParser,
  prev_node: ^lib.ASTNode,
  parent_node: ^lib.ASTNode,
) -> (
  token: lib.Token,
  op_type: lib.OpType,
  precedence: int,
  right_associative: bool,
) {
  i := parser.start
  if i >= len(parser.str) {
    lib.report_parser_error(parser, "Reached end of file")
    return
  }
  // parse statement
  first_char := parser.str[i]
  switch first_char {
  case ' ':
    j := lib.index_after_ascii_char(parser.str, i, ' ')
    token.slice = parser.str[i:j]
    token.type = int(TokenType.Whitespace)
    op_type = lib.OpType.Ignore
  case '/':
    token.slice = parser.str[i:]
    if lib.starts_with(token.slice, "//") {
      j := lib.index_newline(parser.str, i + 2)
      token.slice = parser.str[i:j]
      token.type = int(TokenType.SingleLineComment)
      op_type = lib.OpType.Ignore
    } else if lib.starts_with(token.slice, "/*") {
      j := lib.index_after(parser.str, i + 2, "*/")
      token.slice = parser.str[i:j]
      token.type = int(TokenType.MultiLineComment)
      op_type = lib.OpType.Ignore
    } else {
      lib.report_parser_error(parser, fmt.tprintf("'%v' not implemented yet.", rune(first_char)))
    }
  case '0' ..= '9':
    value, j := parse_int(parser.str, i)
    token.slice = parser.str[i:j]
    token.type = int(TokenType.Int)
    token.user_data = uintptr(value)
    op_type = lib.OpType.Value
  case '"', '\'':
    string_value: string
    j: int
    if first_char == '"' {
      string_value, j = parseString_evalEscapes(parser.str, i)
    } else {
      string_value, j = parseString_keepEscapes(parser.str, i)
    }
    token.slice = parser.str[i:j]
    token.type = int(TokenType.String)
    string_slice := new(string)
    string_slice^ = string_value
    token.user_data = uintptr(string_slice)
    op_type = lib.OpType.Value
  case '(':
    token.slice = parser.str[i:i + 1]
    token.type = int(TokenType.LeftBracket)
    token.user_data = 0
    op_type = lib.OpType.LeftBracket
  case ')':
    token.slice = parser.str[i:i + 1]
    token.type = int(TokenType.RightBracket)
    token.user_data = 0
    op_type = lib.OpType.RightBracket
  case '$', 'A' ..= 'Z', '_', 'a' ..= 'z':
    // parse value
    if parent_node_is_expression(parent_node) {
      //fmt.printfln("parent is expression: %v, %v", parent_node, TokenType(parent_node.type))
      j := lib.index_after_ascii(parser.str, i + 1, VARIABLE_CONTINUE_CHARS)
      token.slice = parser.str[i:j]
      if token.slice == "arg" {
        token.type = int(TokenType.StringArg)
      } else {
        token.type = int(TokenType.Name)
      }
      op_type = lib.OpType.Value
      return
    }
    // parse runnable
    if prev_node == nil || TokenType(prev_node.type) == .Newline {
      j := lib.index_after_ascii(parser.str, i, RUNNABLE_CHARS)
      if parser.str[j - 1] == ':' {
        token.user_data = uintptr((j - 1) - i)
        j = lib.index_after_newline(parser.str, j)
        token.slice = parser.str[i:j]
        token.type = int(TokenType.Runnable)
        precedence = 1
        right_associative = true
        break
      }
    }
    /* NOTE: most linux shells only allow `[A-Z_a-z][0-9A-Z_a-z]*` */
    j := lib.index_after_ascii(parser.str, i, VARIABLE_CHARS)
    token.slice = parser.str[i:j]
    if j < len(parser.str) {
      switch parser.str[j] {
      case '(':
        lib.report_parser_error(parser, "TODO: function call?")
        return
      }
    }
    // parse if
    if token.slice == "if" {
      token.slice = parser.str[i:i + 2]
      token.type = int(TokenType.IfStatement)
      op_type = lib.OpType.BinarySuffix
      precedence = 3
      return
    }
    // parse declaration or if condition
    j = lib.index_after_ascii_char(parser.str, j, ' ')
    if lib.starts_with(parser.str[j:], "::") ||
       lib.starts_with(parser.str[j:], ":=") ||
       lib.starts_with(parser.str[j:], "+=") ||
       lib.starts_with(parser.str[j:], "-=") ||
       lib.starts_with(parser.str[j:], ".=") ||
       (prev_node != nil && TokenType(prev_node.type) == .IfStatement && prev_node.left == nil) {
      token.type = int(TokenType.Name)
      op_type = lib.OpType.Value
      return
    }
    // else parse command
    j = lib.index_newline(parser.str, j)
    token.slice = parser.str[i:j]
    token.type = int(TokenType.Command)
    op_type = lib.OpType.Value
    return
  case '\n', '\r':
    j := lib.index_after_newlines(parser.str, i)
    token.slice = parser.str[i:j]
    token.type = int(TokenType.Newline)
    precedence = 2
  case ':':
    j := lib.index_ascii(parser.str, i, "\n\r ")
    token.slice = parser.str[i:j]
    //fmt.printfln("prev_node: %v", prev_node)
    if prev_node == nil || TokenType(prev_node.type) != .Name {
      lib.report_parser_error(parser, "Declaration missing a name")
    }
    if token.slice == "::" {
      token.type = int(TokenType.DeclareConstant)
      precedence = 4
    } else if token.slice == ":=" {
      token.type = int(TokenType.DeclareAssign)
      precedence = 4
    } else {
      lib.report_parser_error(parser, fmt.tprintf("Invalid operator '%v'", token.slice))
    }
  case '&':
    // NOTE: follow https://odin-lang.org/docs/overview/#operator-precedence
    if i + 1 < len(parser.str) && parser.str[i + 1] == '&' {
      token.slice = parser.str[i:i + 2]
      token.type = int(TokenType.LogicalAnd)
      precedence = 14
    } else {
      token.slice = parser.str[i:i + 1]
      token.type = int(TokenType.BitAnd)
      precedence = 17
    }
  case '+':
    if i + 1 < len(parser.str) && parser.str[i + 1] == '=' {
      token.slice = parser.str[i:i + 2]
      token.type = int(TokenType.PlusAssign)
      precedence = 4
    } else {
      token.slice = parser.str[i:i + 1]
      token.type = int(TokenType.Plus)
      precedence = 16
    }
  case '-':
    value, j := parse_int(parser.str, i)
    if j != i {
      // negative integer
      token.slice = parser.str[i:j]
      token.type = int(TokenType.Int)
      token.user_data = uintptr(value)
      op_type = lib.OpType.Value
    } else if i + 1 < len(parser.str) && parser.str[i + 1] == '=' {
      token.slice = parser.str[i:i + 2]
      token.type = int(TokenType.MinusAssign)
      precedence = 4
    } else {
      token.slice = parser.str[i:i + 1]
      token.type = int(TokenType.Minus)
      precedence = 16
    }
  case '|':
    if i + 1 < len(parser.str) && parser.str[i + 1] == '|' {
      token.slice = parser.str[i:i + 2]
      token.type = int(TokenType.LogicalOr)
      precedence = 13
    } else {
      token.slice = parser.str[i:i + 1]
      token.type = int(TokenType.BitOr)
      precedence = 16
    }
  case '!':
    token.slice = parser.str[i:i + 1]
    token.type = int(TokenType.LogicalNot)
    op_type = .Unary
  case '.':
    if i + 1 < len(parser.str) {
      if i + 1 < len(parser.str) && parser.str[i + 1] == '=' {
        token.slice = parser.str[i:i + 2]
        token.type = int(TokenType.ConcatArgsAssign)
        precedence = 4
        break
      } else if parser.str[i + 1] == ' ' {
        token.slice = parser.str[i:i + 1]
        token.type = int(TokenType.ConcatArgs)
        precedence = 15
        break
      }
    }
    fallthrough
  case:
    if prev_node == nil {
      j := lib.index_newline(parser.str, i)
      token.slice = parser.str[i:j]
      if lib.starts_with(token.slice, "?? ") {
        token.type = int(TokenType.OptionalSupressedCommand)
        op_type = lib.OpType.Value
      } else if lib.starts_with(token.slice, "? ") {
        token.type = int(TokenType.OptionalCommand)
        op_type = lib.OpType.Value
      } else {
        token.type = int(TokenType.Command)
        op_type = lib.OpType.Value
      }
    } else {
      lib.report_parser_error(parser, fmt.tprintf("Invalid character: '%v'", rune(first_char)))
    }
  }
  return
}

// error reporting
assertf :: #force_inline proc(condition: bool, format: string, args: ..any, loc := #caller_location) {
  if !condition {
    report_error(format, ..args, loc = loc)
  }
}
@(cold)
report_error :: proc(format: string, args: ..any, loc := #caller_location) -> ! {
  when IS_DEBUG_VERSION {
    fmt.assertf(false, format, ..args, loc = loc)
  } else {
    fmt.printfln(format, ..args)
    os.exit(1)
  }
  intrinsics.trap()
}
/* NOTE: Slow search of line number + column number! */
ice_file: string
get_location_of :: proc {
  get_location_of_node,
  get_location_of_index,
}
get_location_of_node :: proc(node: ^lib.ASTNode, column_offset := 0) -> string {
  node_index := uintptr(raw_data(node.slice)) - uintptr(raw_data(ice_file))
  return get_location_of_index(int(node_index), column_offset)
}
get_location_of_index :: proc(index: int, column_offset := 0) -> string {
  line := 1
  for i in 0 ..< index {
    line += int(ice_file[i] == '\n') // NOTE: fuck Mac for now
  }
  column := 1
  for i := index - 1; i >= 0 && ice_file[i] != '\n'; i -= 1 {
    column += 1
  }
  //fmt.printfln("i: %v, %v", node, index)
  return fmt.tprintf(".ice(%v:%v)", line, column + column_offset)
}

// main
main :: proc() {
  // read config from `.ice`
  ice_file_bytes, ice_file_err := os.read_entire_file(".ice", allocator = context.allocator)
  assert(ice_file_err == nil, "Failed to open .ice")
  ice_file = string(ice_file_bytes)
  // parse the config
  ast, parse_err, parse_err_i := lib.parse_tree(ice_file, parse_ice)
  //when IS_DEBUG_VERSION {lib.print_ast(ast)}
  if parse_err != "" {
    report_error("%v: %v", get_location_of(parse_err_i), parse_err)
  }
  // find runnable options
  runnables_map: map[string]^lib.ASTNode
  runnables_list: [dynamic]string
  for curr := ast; curr != nil && curr.type == int(TokenType.Runnable); curr = curr.right {
    runnable_name := curr.slice[:curr.user_data]
    runnable := curr.right
    if TokenType(runnable.type) == .Runnable {runnable = runnable.left}
    if runnable_name in runnables_map {
      report_error("%v: Redeclaration of runnable %v", get_location_of(curr), runnable_name)
    }
    runnables_map[runnable_name] = runnable
    append(&runnables_list, runnable_name)
  }
  // parse ice args
  arg_i := 1
  ice_args := struct {
    print_help:               bool,
    print_env_vars:           bool,
    fail_on_missing_env_file: bool,
    env_file_name:            string,
    selected_runnable_name:   string,
  } {
    env_file_name = ".env",
  }
  os_args := shell_getCommandLineArgs()
  for arg_i < len(os_args) {
    next_arg := os_args[arg_i]
    if strings.starts_with(next_arg, "-") {
      if len(next_arg) >= 2 && next_arg[1] == '/' {
        /* noop */
      } else if strings.starts_with(next_arg, "-env:") {
        ice_args.env_file_name = strings.concatenate({".env.", next_arg[5:]})
        ice_args.fail_on_missing_env_file = true
      } else if next_arg == "-p" {
        ice_args.print_env_vars = true
      } else if next_arg == "--help" {
        ice_args.print_help = true
      } else {
        report_error("Error: Unknown arg: %v", next_arg)
      }
      arg_i += 1
    } else {
      ice_args.selected_runnable_name = next_arg
      arg_i += 1
      break
    }
  }
  if ice_args.print_help {
    fmt.printfln("ice %v:", VERSION)
    fmt.println("  ice [..ice_args]                     - print version and runnable options")
    fmt.println("  ice [..ice_args] <runnable> [..ARGS] - run selected option")
    fmt.println("    -p                                 - print env variables (defaults to .env file)")
    fmt.println("    -env:<env_name>                    - use env variables from .env.<env_name>")
    return
  }
  // parse command args
  data := InterpreterData{}
  args: strings.Builder
  rest_args: strings.Builder
  runnable_arg_count := 0
  {
    runnable, runnable_ok := runnables_map[ice_args.selected_runnable_name]
    if runnable_ok {
      ast_walk_leaves(runnable, &runnable_arg_count, proc(node: ^lib.ASTNode, runnable_arg_count: ^int) {
        if TokenType(node.type) == .StringArg {
          runnable_arg_count^ += 1
        }
      })
    }
  }
  // `ARGS`
  if arg_i < len(os_args) {
    fmt.sbprint(&args, os_args[arg_i])
    for arg in os_args[arg_i + 1:] {
      fmt.sbprintf(&args, " %v", arg)
    }
  }
  // `REST_ARGS`
  if arg_i + runnable_arg_count < len(os_args) {
    fmt.sbprint(&rest_args, os_args[arg_i + runnable_arg_count])
    for arg in os_args[arg_i + runnable_arg_count + 1:] {
      fmt.sbprintf(&rest_args, " %v", arg)
    }
  }
  // `foo :: arg`
  for arg in os_args[arg_i:] {
    append(&data.args, arg)
  }
  data.variables["ARGS"] = Variable{strings.to_string(args), {.Readonly, .UsesREST_ARGS}}
  data.variables["REST_ARGS"] = Variable{strings.to_string(rest_args), {.Readonly, .UsesREST_ARGS}}
  // add OS constants
  data.variables["OS_WINDOWS"] = Variable{ODIN_OS == .Windows ? 1 : 0, {.Readonly}}
  data.variables["OS_LINUX"] = Variable{ODIN_OS == .Linux ? 1 : 0, {.Readonly}}
  data.variables["OS_MAC"] = Variable{ODIN_OS == .Darwin ? 1 : 0, {.Readonly}}
  OS_IS_BSD :: ODIN_OS == .FreeBSD || ODIN_OS == .OpenBSD || ODIN_OS == .NetBSD
  data.variables["OS_BSD"] = Variable{OS_IS_BSD ? 1 : 0, {.Readonly}}
  // add terminal constants
  data.terminal = shell_getType()
  data.variables["TERM_POWERSHELL1"] = Variable{int(data.terminal == .Powershell1), {.Readonly}}
  data.variables["TERM_POWERSHELL2"] = Variable{int(data.terminal == .Powershell2), {.Readonly}}
  data.variables["TERM_SH"] = Variable{int(data.terminal == .Sh), {.Readonly}}
  // add environment variables
  parent_env, parent_env_err := os.environ(context.temp_allocator)
  assertf(parent_env_err == nil, "Bug: Failed to get parent environment")
  for assignment in parent_env {
    if len(assignment) == 0 {continue}
    j := lib.index_ascii_char(assignment, 0, '=')
    key := assignment[:j]
    k := j + 1
    value := assignment[k:len(assignment)]
    data.variables[fmt.tprintf("$%v", key)] = Variable{value, {.Readonly}}
  }
  // add `.env` file
  env_file, env_file_err := os.read_entire_file_from_path(ice_args.env_file_name, allocator = context.allocator)
  if ice_args.fail_on_missing_env_file {
    assert(env_file_err == nil, fmt.tprintf("Failed to open %v", ice_args.env_file_name))
  }
  debug_env_file_vars: map[string]string
  if env_file_err == nil {
    env_file := string(env_file)
    i := 0
    j := 0
    for j < len(env_file) {
      for {
        i = lib.index_after_ascii(env_file, i, " \r\n")
        if i < len(env_file) && env_file[i] == '#' {
          i = lib.index_newline(env_file, i)
        } else {
          break
        }
      }
      j = lib.index_ascii(env_file, i, "=#\r\n")
      left := strings.trim(env_file[i:j], " ")
      if j < len(env_file) && env_file[j] == '=' {
        j = min(j + 1, len(env_file))
      }
      j = lib.index_after_ascii_char(env_file, j, ' ')
      right: string
      k: int
      if j < len(env_file) && env_file[j] == '"' {
        right, k = parseString_evalEscapes(env_file, j)
      } else if j < len(env_file) && env_file[j] == '\'' {
        right, k = parseString_keepEscapes(env_file, j)
      } else {
        k = lib.index_ascii(env_file, j, "#\r\n")
        right = strings.trim(env_file[j:k], " ")
      }
      if len(right) > 0 {
        data.variables[fmt.tprintf("$%v", left)] = Variable{right, {}}
        debug_env_file_vars[left] = right
      }
      i = lib.index_newline(env_file, k)
    }
  }
  working_directory, working_directory_err := os.get_working_directory(context.allocator)
  assert(working_directory_err == nil)
  data.working_directory = working_directory
  data.variables["$PWD"] = Variable{data.working_directory, {.Readonly}}
  // get setup code
  setup := ast.left
  // print runnable options
  if ice_args.selected_runnable_name == "" {
    fmt.printfln("ice %v:", VERSION)
    root_directory := data.working_directory
    for runnable_name in runnables_list {
      runnable := runnables_map[runnable_name]
      sb := strings.builder_make()
      arg_data := copyInterpreter(data, root_directory, &sb)
      fmt.sbprintf(&sb, "  ice %v", runnable_name)
      start_len := len(sb.buf)
      runInterpreter(setup, &arg_data)
      arg_data.collect_variable_flags = true
      runInterpreter(runnable, &arg_data)
      has_positional_args := len(sb.buf) != start_len
      if .UsesREST_ARGS in arg_data.used_variable_flags {
        fmt.sbprint(&sb, has_positional_args ? " [..REST_ARGS]" : " [..ARGS]")
      }
      fmt.println(strings.to_string(sb))
    }
    if ice_args.print_env_vars {
      for k, v in debug_env_file_vars {
        fmt.printf("$%v := \"%v\"\n", k, v)
      }
    }
    return
  } else {
    // run the user setup code
    data.execute_commands = true
    runInterpreter(setup, &data)
    // run the selected runnable
    selected_runnable, runnable_exists := runnables_map[ice_args.selected_runnable_name]
    assertf(runnable_exists, "Error: Runnable '%v' does not exist", ice_args.selected_runnable_name)
    runInterpreter(selected_runnable, &data)
  }
}

// interpreter
InterpreterData :: struct {
  execute_commands:       bool,
  collect_variable_flags: bool,
  used_variable_flags:    VariableFlags,
  sb:                     ^strings.Builder,
  args:                   [dynamic]string,
  next_arg_index:         int,
  variables:              Variables,
  working_directory:      string,
  terminal:               ShellType,
}
Variables :: map[string]Variable
VariableFlags :: bit_set[enum {
  Readonly,
  UsesREST_ARGS,
}]
Variable :: struct {
  value: VariableValue,
  flags: VariableFlags,
}
VariableValue :: union {
  int,
  string,
}
get_VariableType :: proc(value: VariableValue) -> string {
  switch v in value {
  case int:
    return "int"
  case string:
    return "string"
  }
  unimplemented()
}
copyInterpreter :: proc(data: InterpreterData, working_directory: string, sb: ^strings.Builder) -> (new_data: InterpreterData) {
  new_data.args = data.args
  new_data.terminal = data.terminal
  new_data.working_directory = working_directory
  new_data.sb = sb
  new_variables := make(map[string]Variable)
  for k, v in data.variables {
    new_variables[k] = v
  }
  new_data.variables = new_variables
  return
}
ast_walk_leaves :: proc(node: ^lib.ASTNode, user_data: ^$T, callback: proc(node: ^lib.ASTNode, user_data: ^T)) {
  if node == nil {return}
  if node.left == nil && node.right == nil {
    callback(node, user_data)
  }
  ast_walk_leaves(node.left, user_data, callback)
  ast_walk_leaves(node.right, user_data, callback)
}
ast_walk_lines :: proc(node: ^lib.ASTNode, user_data: ^$T, callback: proc(node: ^lib.ASTNode, user_data: ^T)) {
  if node == nil {return}
  if node.type == int(TokenType.Newline) {
    ast_walk_lines(node.left, user_data, callback)
    ast_walk_lines(node.right, user_data, callback)
  } else {
    callback(node, user_data)
  }
}
runInterpreter :: proc(parent: ^lib.ASTNode, data: ^InterpreterData) {
  ast_walk_lines(
    parent,
    data,
    proc(node: ^lib.ASTNode, data: ^InterpreterData) {
      node := node
      variable_flags: VariableFlags
      #partial switch TokenType(node.type) {
      case .DeclareConstant:
        variable_flags = {.Readonly}
        fallthrough
      case .DeclareAssign:
        name := node.left.slice
        if name in data.variables {
          variable := data.variables[name]
          if data.execute_commands && .Readonly in variable.flags {
            report_error("%v: Cannot redeclare constant '%v'", get_location_of(node), name)
          }
        }
        value, value_flags := evalExpression(node.right, data, !data.execute_commands, name)
        variable_flags |= value_flags &~ {.Readonly}
        switch v in value {
        case int:
          data.variables[name] = Variable{v, variable_flags}
        case string:
          expanded, expand_flags := expandString(node, v, data)
          data.variables[name] = Variable{expanded, variable_flags | (expand_flags &~ {.Readonly})}
        }
      case .PlusAssign, .MinusAssign, .ConcatArgsAssign:
        name := node.left.slice
        if name not_in data.variables {
          report_error("%v: Undeclared variable '%v'", get_location_of(node), name)
        }
        variable := &data.variables[name]
        if data.execute_commands && .Readonly in variable.flags {
          report_error("%v: Cannot assign to constant '%v'", get_location_of(node), name)
        }
        op_node := node
        #partial switch TokenType(node.type) {
        case .PlusAssign:
          op_node.type = int(TokenType.Plus)
        case .MinusAssign:
          op_node.type = int(TokenType.MinusAssign)
        case .ConcatArgsAssign:
          op_node.type = int(TokenType.ConcatArgs)
        }
        value, value_flags := evalExpression(op_node, data, false, "")
        variable.value = value
        variable.flags = value_flags &~ {.Readonly}
      case .IfStatement:
        condition, _ := evalExpression_asBool(node.left, data, true, "")
        then_statement := node.right
        if condition {
          runInterpreter(then_statement, data)
        }
      case .Command, .OptionalCommand, .OptionalSupressedCommand:
        // expand the command
        command: string
        is_optional: bool
        supress_stderr: bool
        #partial switch TokenType(node.type) {
        case .Command:
          command = node.slice
        case .OptionalCommand:
          command = node.slice[2:]
          is_optional = true
        case .OptionalSupressedCommand:
          command = node.slice[3:]
          is_optional = true
          supress_stderr = true
        }
        command_flags: VariableFlags
        command, command_flags = expandString(node, command, data)
        if data.collect_variable_flags {
          data.used_variable_flags |= command_flags
        }
        if !data.execute_commands {return}
        // abort on rm aliases
        command_starts_with :: proc(command, prefix: string) -> bool {
          if command == prefix {return true}
          if lib.starts_with(command, prefix) && len(command) > len(prefix) && command[len(prefix)] == ' ' {return true}
          return false
        }
        /* from `Get-Help Remove-Item` */
        RM_ALIASES :: []string {
          "ri",
          "rm",
          "rmdir", // NOTE: Windows aliases all of these to Remove-Item, which is capable of recursively deleting the whole OS
          "del",
          "erase",
          "rd",
        }
        for rm_alias in RM_ALIASES {
          if command_starts_with(command, rm_alias) {
            report_error("%v: Suspicious command: '%v', aborting.", get_location_of(node), command)
          }
        }
        // `cd` pseudocommand
        CD_COMMAND :: "cd"
        if command_starts_with(command, CD_COMMAND) {
          if len(command) < len(CD_COMMAND) + 1 {
            report_error("%v: cd requires a path", get_location_of(node))
          }
          diff := getCommandArg(command, CD_COMMAND)
          new_dir := getSafeDir(node, CD_COMMAND, diff, data)
          fmt.printfln("cd %v", new_dir)
          data.working_directory = new_dir
          return
        }
        // `cleandir` pseudocommand
        CLEANDIR_COMMAND :: "cleandir"
        if command_starts_with(command, CLEANDIR_COMMAND) {
          if len(command) < len(CLEANDIR_COMMAND) + 1 {
            report_error("%v: cleandir requires a path", get_location_of(node))
          }
          diff := getCommandArg(command, CLEANDIR_COMMAND)
          start_dir := getSafeDir(node, CLEANDIR_COMMAND, diff, data)
          fmt.printfln("cleandir %v", start_dir)
          // find files and directories
          files_to_delete := make([dynamic]string)
          dirs_to_delete := make([dynamic]string)
          if !os.is_dir(start_dir) {
            report_error("%v: %v is not a directory", get_location_of(node), start_dir)
          }
          walker := os.walker_create(start_dir)
          for info in os.walker_walk(&walker) {
            #partial switch info.type {
            case .Directory:
              append(&dirs_to_delete, strings.clone(info.fullpath))
            case .Regular, .Symlink:
              append(&files_to_delete, strings.clone(info.fullpath))
            case:
              report_error("%v: Suspicious file type: %v, %v", get_location_of(node), info.type, info.fullpath)
            }
          }
          os.walker_destroy(&walker)
          // try to open and close all files
          #reverse for file_path in files_to_delete {
            file, file_err := os.open(file_path, {.Read, .Write})
            if file_err != nil {
              report_error("%v: Failed to open file %v", get_location_of(node), file_path)
            }
            file_err = os.close(file)
            if file_err != nil {
              report_error("%v: Failed to close file %v", get_location_of(node), file_path)
            }
          }
          // delete the files and directories
          #reverse for file_path in files_to_delete {
            os.remove(file_path)
          }
          #reverse for dir_path in dirs_to_delete {
            os.remove(dir_path)
          }
          return
        }
        // regular command
        multiline_command_sb := strings.builder_make()
        shell_escapeForMultilineCommand(&multiline_command_sb, command, data.terminal)
        multiline_command := strings.to_string(multiline_command_sb)
        fmt.println(multiline_command)
        return_code := shell_execute(node, multiline_command, is_optional, supress_stderr, data)
        if !is_optional && return_code != 0 {
          report_error("%v: Got return code %v, aborting.", get_location_of(node), return_code)
        }
      case:
        report_error("Bug: Unsupported node.type: %v: %v", get_location_of(node), TokenType(node.type))
      }
    },
  )
}
evalExpression :: proc(
  node: ^lib.ASTNode,
  data: ^InterpreterData,
  default_to_empty_str: bool,
  variable_name: string,
) -> (
  VariableValue,
  VariableFlags,
) {
  report_unsupported_operator :: proc(node: ^lib.ASTNode, data: ^InterpreterData, operator: string, left, right: VariableValue) {
    if (data.execute_commands) {
      report_error(
        "%v: Unsupported operator %v between %v(%v) and %v(%v)",
        get_location_of(node),
        operator,
        get_VariableType(left),
        left,
        get_VariableType(right),
        right,
      )
    }
  }
  getLR_ints :: proc(node: ^lib.ASTNode, data: ^InterpreterData, default_to_empty_str: bool, operator: string) -> (int, int) {
    left, _ := evalExpression(node.left, data, default_to_empty_str, "")
    right, _ := evalExpression(node.right, data, default_to_empty_str, "")
    l, left_is_int := left.(int)
    r, right_is_int := right.(int)
    if !left_is_int || !right_is_int {
      report_unsupported_operator(node, data, operator, left, right)
    }
    return l, r
  }

  #partial switch TokenType(node.type) {
  case .Int:
    return int(node.user_data), {}
  case .String:
    string_ptr := (^string)(node.user_data)
    return expandString(node, string_ptr^, data)
  case .BitAnd:
    left, right := getLR_ints(node, data, default_to_empty_str, "&")
    return left & right, {}
  case .BitOr:
    left, right := getLR_ints(node, data, default_to_empty_str, "|")
    return left | right, {}
  case .ConcatArgs:
    left, left_flags := evalExpression(node.left, data, default_to_empty_str, "")
    right, right_flags := evalExpression(node.right, data, default_to_empty_str, "")
    l, left_is_string := left.(string)
    r, right_is_string := right.(string)
    if !left_is_string || !right_is_string {
      report_unsupported_operator(node, data, ".", left, right)
    }
    joiner := ""
    if l != "" && r != "" && !lib.ends_with(l, " ") && !lib.starts_with(r, " ") {
      joiner = " "
    }
    str, _ := strings.concatenate({l, joiner, r})
    return str, left_flags | right_flags
  case .Plus:
    left, left_flags := evalExpression(node.left, data, default_to_empty_str, "")
    right, right_flags := evalExpression(node.right, data, default_to_empty_str, "")
    switch l in left {
    case int:
      r, r_is_int := right.(int)
      if r_is_int {
        return l + r, left_flags | right_flags
      }
    case string:
      r, r_is_string := right.(string)
      if r_is_string {
        str, _ := strings.concatenate({l, r})
        return str, left_flags | right_flags
      }
    }
    if default_to_empty_str {
      return "", left_flags | right_flags
    }
    report_unsupported_operator(node, data, "+", left, right)
  case .Minus:
    left, right := getLR_ints(node, data, default_to_empty_str, "-")
    return left - right, {}
  case .LogicalAnd:
    left, left_flags := evalExpression_asBool(node.left, data, default_to_empty_str, "")
    right, right_flags := evalExpression_asBool(node.right, data, default_to_empty_str, "")
    return int(left && right), left_flags | right_flags
  case .LogicalOr:
    left, left_flags := evalExpression_asBool(node.left, data, default_to_empty_str, "")
    right, right_flags := evalExpression_asBool(node.right, data, default_to_empty_str, "")
    return int(left || right), left_flags | right_flags
  case .LogicalNot:
    left, left_flags := evalExpression_asBool(node.left, data, default_to_empty_str, variable_name)
    return int(!left), left_flags
  case .StringArg:
    arg_index := data.next_arg_index
    data.next_arg_index += 1
    if arg_index < len(data.args) {
      arg := data.args[arg_index]
      return arg, {}
    } else {
      if !data.execute_commands {
        if variable_name != "" {
          fmt.sbprintf(data.sb, " <%v>", variable_name)
        } else {
          fmt.sbprintf(data.sb, " <%v>", arg_index)
        }
      }
      if default_to_empty_str {
        return "", {}
      } else if variable_name == "" {
        report_error("%v: Missing argument", get_location_of(node))
      } else {
        report_error("%v: Missing argument: <%v>", get_location_of(node), variable_name)
      }
    }
  case .Name:
    name := node.slice
    value, variable_exists := data.variables[name]
    if variable_exists {
      return value.value, value.flags
    } else if default_to_empty_str {
      return "", {}
    } else {
      report_error("%v: Undeclared variable '%v'", get_location_of(node), name)
    }
  }
  report_error("Bug: Unhandled expression type: %v: %v", get_location_of(node), TokenType(node.type))
}
evalExpression_asBool :: proc(
  node: ^lib.ASTNode,
  data: ^InterpreterData,
  default_to_empty_str: bool,
  variable_name: string,
) -> (
  bool,
  VariableFlags,
) {
  value, value_flags := evalExpression(node, data, default_to_empty_str, variable_name)
  switch v in value {
  case int:
    return v != 0, value_flags
  case string:
    return v != "", value_flags
  }
  return false, value_flags
}
getCommandArg :: proc(command, prefix: string) -> string {
  i := len(prefix) + 1
  j := lib.index_ascii(command, i, " #")
  return command[i:j]
}
/* Get path relative to working directory and abort if path is unsafe */
getSafeDir :: proc(node: ^lib.ASTNode, command: string, diff: string, data: ^InterpreterData) -> string {
  unsafe_dir: string
  if lib.starts_with(diff, "/") {
    starting_dir := data.variables["$PWD"].value.(string)
    unsafe_dir = diff == "/" ? starting_dir : strings.concatenate({starting_dir, diff})
  } else {
    unsafe_dir = strings.concatenate({data.working_directory, "/", diff})
  }
  if lib.contains(unsafe_dir, "..") {
    report_error("%v: %v path must not contain \"..\": %v", get_location_of(node), command, unsafe_dir)
  }
  return unsafe_dir
}
expandString :: proc(node: ^lib.ASTNode, str: string, data: ^InterpreterData) -> (string, VariableFlags) {
  sb := strings.builder_make_none()
  i := 0
  string_flags: VariableFlags
  for {
    j := lib.index_ascii_char(str, i, '$')
    if j >= len(str) {
      fmt.sbprint(&sb, str[i:j])
      break
    }

    get_env_variable :: proc(
      node: ^lib.ASTNode,
      sb: ^strings.Builder,
      str: string,
      j, name_offset: int,
      data: ^InterpreterData,
      by_value: bool,
      loc := #caller_location,
    ) -> (
      int,
      VariableFlags,
    ) {
      k := lib.index_after_ascii(str, j + name_offset + 1, VARIABLE_CONTINUE_CHARS)
      variable_name := fmt.tprintf("$%v", str[j + name_offset:k])
      // by value
      variable, variable_exists := data.variables[variable_name]
      if data.collect_variable_flags {
        data.used_variable_flags |= variable.flags
      }
      if by_value {
        if data.execute_commands {
          if !variable_exists {
            report_error("%v: Undeclared variable '%v'", get_location_of(node, j), variable_name, loc = loc)
          }
        } else {
          variable.value = ""
        }
        fmt.sbprint(sb, variable.value)
        return k, variable.flags
      }
      // by name
      if data.execute_commands && !variable_exists {
        when IS_DEBUG_VERSION {fmt.printfln("str[j:]: '%v'", str[j + name_offset:])}
        report_error("%v: Undeclared variable '%v'", get_location_of(node, j), variable_name, loc = loc)
      }
      when ODIN_OS == .Windows {
        fmt.sbprintf(sb, "$env:%v", variable_name[1:])
      } else {
        fmt.sbprint(sb, variable_name) // NOTE: posix shells already interpret `$var` correctly
      }
      return k, variable.flags
    }
    get_variable :: proc(
      node: ^lib.ASTNode,
      sb: ^strings.Builder,
      str: string,
      j, name_offset: int,
      data: ^InterpreterData,
      loc := #caller_location,
    ) -> (
      int,
      VariableFlags,
    ) {
      k := lib.index_after_ascii(str, j + name_offset, VARIABLE_CONTINUE_CHARS)
      variable_name := str[j + name_offset:k]
      variable, variable_exists := data.variables[variable_name]
      if data.collect_variable_flags {
        data.used_variable_flags |= variable.flags
      }
      if data.execute_commands {
        if !variable_exists {
          when IS_DEBUG_VERSION {fmt.printfln("str[j:]: '%v'", str[j:])}
          report_error("%v: Undeclared variable '%v'", get_location_of(node, j), variable_name, loc = loc)
        }
      } else {
        variable.value = ""
      }
      fmt.sbprint(sb, variable.value)
      return k, variable.flags
    }
    variable_flags: VariableFlags
    if j + 1 >= len(str) || str[j + 1] != '$' {
      switch str[j + 1] {
      case '"':
        // env variable name
        fmt.sbprint(&sb, str[i:j])
        i, variable_flags = get_env_variable(node, &sb, str, j, 2, data, false)
      case '\'':
        // ' escaped env variable
        fmt.sbprint(&sb, str[i:j])
        value_sb: strings.Builder
        i, variable_flags = get_env_variable(node, &value_sb, str, j, 2, data, true)
        value := strings.to_string(value_sb)
        shell_escapeForSingleQuoteString(&sb, value)
      case '0' ..= '9', 'A' ..= 'Z', '_', 'a' ..= 'z':
        // NOTE: must match `VARIABLE_CONTINUE_CHARS`
        // env variable
        fmt.sbprint(&sb, str[i:j])
        i, variable_flags = get_env_variable(node, &sb, str, j, 1, data, true)
      case:
        // non variable character
        fmt.sbprint(&sb, str[i:j + 1])
        i = j + 1
      }
    } else if j + 2 >= len(str) || str[j + 2] != '$' {
      fmt.sbprint(&sb, str[i:j])
      switch str[j + 2] {
      case '"':
        // " escaped variable
        value_sb: strings.Builder
        i, variable_flags = get_variable(node, &value_sb, str, j, 3, data)
        value := strings.to_string(value_sb)
        shell_escapeForDoubleQuoteString(&sb, value)
      case '\'':
        // ' escaped variable
        value_sb: strings.Builder
        i, variable_flags = get_variable(node, &value_sb, str, j, 3, data)
        value := strings.to_string(value_sb)
        shell_escapeForSingleQuoteString(&sb, value)
      case:
        // variable
        i, variable_flags = get_variable(node, &sb, str, j, 2, data)
      }
    } else if j + 2 < len(str) && str[j + 2] == '$' {
      fmt.sbprint(&sb, str[i:j])
      next_char: u8
      if j + 3 < len(str) {
        next_char = str[j + 3]
      }
      switch next_char {
      case '"':
        when ODIN_OS == .Windows {
          fmt.sbprint(&sb, "`$")
        } else {
          fmt.sbprint(&sb, "\\$")
        }
        i = j + 4
      case:
        fmt.sbprint(&sb, '$')
        i = j + 3
      }
    } else {
      fmt.sbprint(&sb, str[i:j + 1])
      i = j + 1
    }
    string_flags |= variable_flags
  }
  return strings.to_string(sb), string_flags
}

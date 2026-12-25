package lib
import "core:fmt"
import "core:strings"

TokenType :: int
OpType :: enum {
  Binary = 0,
  BinarySuffix,
  Ignore,
  Value,
  Unary,
  LeftBracket,
  RightBracket,
}

TreeParser :: struct {
  str:           string,
  start:         int,
  parser_proc:   ParserProc `fmt:"-"`,
  keep_going:    bool,
  error:         string,
  error_i:       int,
  bracket_count: int,
}
ParserProc :: proc(
  parser: ^TreeParser,
  prev_node, parent_node: ^ASTNode,
) -> (
  token: Token,
  op_type: OpType,
  precedence: int,
  right_associative: bool,
)
ASTNode :: struct {
  using token: Token,
  left, right: ^ASTNode,
}
#assert(size_of(ASTNode) == 48)

Token :: struct {
  slice:     string,
  type:      TokenType,
  user_data: uintptr `fmt:"-"`,
}
#assert(size_of(Token) == 32)

@(private = "file")
_parser_eat_token :: #force_inline proc(parser: ^TreeParser, token: Token) {
  parser.start += len(token.slice)
  parser.keep_going = parser.start < len(parser.str)
}
// TODO: add `file:line:column` prefix to the error
@(cold)
report_parser_error :: proc(parser: ^TreeParser, error: string) {
  parser.keep_going = false
  if len(parser.error) == 0 {
    parser.error = error
    parser.error_i = parser.start
  }
}
@(private = "file")
_parse_recursively :: proc(
  parser: ^TreeParser,
  min_precedence: int,
  parent_node: ^ASTNode,
  allocator := context.temp_allocator,
) -> (
  prev_node: ^ASTNode,
) {
  binary_tail: ^ASTNode
  binary_tail_precedence: int
  unary_tail: ^ASTNode
  tail_is_value := false
  for parser.keep_going {
    token, op_type, precedence, right_associative := parser.parser_proc(parser, prev_node, parent_node)
    //fmt.printfln("token: %v, %v, %v, parent_node: %v", token, op_type, precedence, parent_node != nil ? parent_node.token : Token{})
    if len(token.slice) == 0 || !parser.keep_going {
      report_parser_error(parser, fmt.tprintf("Cannot have token of length 0: %v", token))
      return
    }
    switch op_type {
    case OpType.Binary:
      if precedence < min_precedence || (precedence == min_precedence && !right_associative) {return}
      _parser_eat_token(parser, token)
      node := new(ASTNode, allocator = allocator)
      node.token = token
      node.left = prev_node
      node.right = _parse_recursively(parser, precedence, node, allocator = allocator)
      prev_node = node
      binary_tail = nil
      unary_tail = nil
      tail_is_value = true
    case OpType.BinarySuffix:
      _parser_eat_token(parser, token)
      node := new(ASTNode, allocator = allocator)
      node.token = token
      prev_node = node
      binary_tail = node
      binary_tail_precedence = precedence
      unary_tail = nil
      tail_is_value = false
    case OpType.Ignore:
      _parser_eat_token(parser, token)
    case OpType.Value, OpType.Unary, OpType.LeftBracket:
      if tail_is_value {
        report_parser_error(parser, fmt.tprintf("Cannot have two values in a row: %v, %v", prev_node.token, token))
        return
      }
      _parser_eat_token(parser, token)
      node: ^ASTNode = ---
      if op_type == .LeftBracket {
        // left bracket
        fake_parent := ASTNode {
          token = token,
        }
        parser.bracket_count += 1
        node = _parse_recursively(parser, -1, &fake_parent, allocator = allocator)
        // right bracket
        next_token, next_op_type, _, _ := parser.parser_proc(parser, prev_node, parent_node)
        if next_op_type != .RightBracket || next_token.user_data != token.user_data {
          report_parser_error(parser, "Unclosed left bracket")
          return
        }
        parser.bracket_count -= 1
        _parser_eat_token(parser, next_token)
      } else {
        node = new(ASTNode, allocator = allocator)
        node.token = token
      }
      if prev_node == nil {prev_node = node}
      if binary_tail != nil && binary_tail.left == nil {
        binary_tail.left = node
      }
      if unary_tail != nil {
        unary_tail.left = node
      } else {
        unary_tail = node
      }
      tail_is_value = op_type != .Unary
      if binary_tail != nil && tail_is_value {
        binary_tail.right = _parse_recursively(parser, binary_tail_precedence, binary_tail, allocator = allocator)
        binary_tail = nil
      }
    case OpType.RightBracket:
      if parser.bracket_count == 0 {
        report_parser_error(parser, "Unclosed right bracket")
      }
      return // return until we find the matching left bracket
    }
  }
  return
}
parse_tree :: proc(
  str: string,
  parser_proc: ParserProc,
  start := 0,
  allocator := context.temp_allocator,
) -> (
  node: ^ASTNode,
  err: string,
  err_i: int,
) {
  parser := TreeParser {
    str         = str,
    start       = start,
    parser_proc = parser_proc,
    keep_going  = true,
    error       = "",
  }
  result := _parse_recursively(&parser, -1, nil, allocator = allocator)
  return result, parser.error, parser.error_i
}

repeat :: proc(str: string, count: int, allocator := context.temp_allocator) -> string {
  sb := strings.builder_make_none(allocator = allocator)
  for _ in 0 ..< count {
    fmt.sbprint(&sb, str)
  }
  return strings.to_string(sb)
}
print_ast :: proc(node: ^ASTNode, indent: int = 0) {
  indent_str := repeat(" ", indent)
  fmt.printfln("%v", node.token)
  if node == nil || node.type < 0 {return} /* NOTE: negative node types are used for unary ops and custom data */
  if node.left != nil {
    fmt.printf("%v. ", indent_str)
    print_ast(node.left, indent + 1)
  }
  if node.right != nil {
    fmt.printf("%v- ", indent_str)
    print_ast(node.right, indent + 1)
  }
}

# ice
Ice is an OS-agnostic build system with basic scripting funcionality.

## Usage
Create a `.ice` file in your project root with some runnable options:
```
run:
  odin run src -o:size $$ARGS
debug:
  odin build src -o:none -debug $$ARGS
build:
  odin build src -o:speed -source-code-locations:none $$ARGS
```
- `ice` - print version and runnable options
- `ice <runnable> [..ARGS]` - run the selected option

## Contents
- [Variables](#variables)
- [Arguments](#arguments)
- [Error codes](#error-codes)
- [Terminal/OS](#terminalos)
- [String formatting](#string-formatting)
- [Operators](#operators)

## Variables
```c
MY_ECHO :: "echo"   // declare string constant
values := "foo bar" // set string variable
$var := "0.3"       // set environment variable

vars:                     // declare runnable
  echo hi                 // run command
  echo "values: $$values" // run command using a variable
  echo "var: $var"        // run command using an environment variable
  $$MY_ECHO $$values      // run command using variables
```
- `ice -env:<env_name> <runnable>` - run with env variables from `.env.<env_name>`
- `ice -p` - print env variables from `.env`
- `ice -p -env:<env_name>` - print env variables from `.env.<env_name>`

## Arguments
```c
args:
  /* Run command with positional arguments */
  echo $$ARGS
  odin build $$FIRST_ARG -o:size $$REST_ARGS
args-named:
  /* Run command with named positional arguments */
  FileName :: arg
  Extension :: arg
  ffmpeg -i songs/$$FileName.$$Extension songs/$$FileName.wav
args-multiline:
  /* Run long command with lots of arguments */
  CMD :: "echo hello
    world"
  $$CMD
```
- `ice` prints available arguments

## Error codes
```c
optional:
  /* Run command, and continue even if it fails */
  ? exit 1
  echo "Pass!"
  /* Run command, and stop if the return code is nonzero */
  exit 1
  echo "Fail!" // never runs
```

## Terminal/OS
```c
print-terminal:
  /* Switch based on terminal */
  // execute only if user has powershell 2 (`pwsh`)
  if (TERM_POWERSHELL2) echo "Powershell 2!"
  // execute only if user only has powershell 1 (`powershell`)
  if (TERM_POWERSHELL1) echo "Powershell 1!"
  if (TERM_SH) echo "Sh!"
print-os:
  /* Switch based on OS */
  OS := "?"
  if (OS_WINDOWS) OS := "Windows!"
  if (OS_LINUX) OS := "Linux!"
  if (OS_MAC) OS := "Mac!"
  if (OS_BSD) OS := "BSD!"
  echo $$OS
```
- NOTE: `0` and `""` are considered false.

## String formatting
```c
formatting:
  /* Escape chars */
  Foo := "hello\nworld" // declare string, evaluating escape chars
  Foo := 'hello\nworld' // declare string, preserving escape chars (\t\n\v\f\r)
  /* Env variables  */
  $bar := "foo"         // set environment variable
  echo $bar             // paste environment variable directly
  echo "$"bar"          // format the name of an environment variable for " strings
  echo '$'bar'          // format environment variable for ' strings
  /* Variables  */
  echo $$Foo            // paste variable directly
  echo "$$"Foo"         // format variable for " strings
  echo '$$'Foo'         // format variable for ' strings
  /* Nested escapes */
  Foo_escaped :: "$'Foo"            // escape for inner ' string
  echo "$$$"Foo = '$$"Foo_escaped'" // print name and value and escape for outer " string
```

## Operators
```c
operators:
  /* string */
  WORLD :: "world"
  FOO := "Hello, " + "$$WORLD" // concatenate strings
  FOO := "cmd" . "-arg -arg2" // concatenate args (inserting a space in between if there isn't one already and both strings are not empty)
  /* integer */
  BAR := 1 + 1 // addition
  BAR := 1 - 1 // subtraction
  BAR := 1 & 3 // bitwise and
  BAR := 1 | 2 // bitwise or
  /* integer or string */
  BAZ := OS_LINUX && OS_MAC // logical and (returns 0 or 1)
  BAZ := OS_LINUX || OS_MAC // logical or (returns 0 or 1)
  BAZ := !OS_WINDOWS        // logical not (returns 0 or 1)
```

## Directories
```c
pwd:
  /* Run in project root */
  if (OS_WINDOWS) PWD :: "$(pwd).Path"
  if (!OS_WINDOWS) PWD :: "$(pwd)"
  echo $$PWD
  /* Run in a subdirectory */
  cd src
  echo $$PWD
  /* Run in project root again */
  cd /
  echo $$PWD
```

## Dev
- Build with `odin run src -out:ice-debug.exe -- release`.

## Todo list (do we need any of these?)
- `FOO += " -arg"`, `FOO .= "-arg"`
- show `[..ARGS]` if command uses `$$ARGS` or `$$REST_ARGS` (and remove `$$FIRST_ARG`)
- builtin commands for cleaning dirs safely
- allow single line comments on same line as a command?
- custom flags before `<runnable>` as `foo :: flag`
- ability to run substeps via `! step <..ARGS>`

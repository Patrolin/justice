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
- `ice <runnable>` - run the selected option
- `ice <runnable> <..ARGS>` - run the selected option with `ARGS :: "..."`

## Variables
```c
MY_ECHO :: "echo"   // declare string constant
values := "foo bar" // set string variable
$var := "0.3"       // set environment variable (implicitly passed to all subsequent commands)

bar:                      // declare runnable
  echo hi                 // run command
  echo "values: $$values" // run command using a variable
  echo "var: $var"        // run command using an environment variable
  $$MY_ECHO $$values      // run command using variables
```
- `ice -env:<env_name> <runnable>` - run the selected option with env variables from the `.env.<env_name>` file
- `ice -p` - print variables from the default `.env` file
- `ice -p -env:<env_name>` - print variables from the `.env.<env_name>` file

## Arguments
```c
compile:
  /* Run command with positional arguments */
  echo $$ARGS
  odin $$FIRST_ARG -o:size $$REST_ARGS
convert-wav:
  /* Run command with named positional arguments */
  FileName :: arg
  Extension :: arg
  ffmpeg -i songs/$$FileName.$$Extension songs/$$FileName.wav
multiline-command:
  /* Run long command with lots of arguments */
  CMD :: "echo hello
    world"
  $$CMD
fail:
  /* Run command, and stop if the return code is nonzero */
  exit 1
  echo "Fail!" // never runs
succeed:
  /* Run command, and continue even if it fails */
  ? exit 1
  echo "Pass!"
```
- `ice` prints available arguments

## Switch based on Terminal/OS
```c
print-os:
  /* Switch based on OS */
  OS := "?"
  if (OS_WINDOWS) OS := "Windows!"
  if (OS_LINUX) OS := "Linux!"
  if (OS_MAC) OS := "Mac!"
  if (OS_BSD) OS := "BSD!"
  echo $$OS
print-terminal:
  /* Switch based on terminal */
  // execute only if user has powershell 2 (`pwsh`)
  if (TERM_POWERSHELL2) echo "Powershell 2!"
  // execute only if user only has powershell 1 (`powershell`)
  if (TERM_POWERSHELL1) echo "Powershell 1!"
  if (TERM_SH) echo "Sh!"
```
- `0` and `""` are considered false.

## String formatting
```c
  /* String formatting */
  FOO :: "hello\nworld" // declare string, evaluating escape chars (\t\n\v\f\r)
  BAR :: 'hello\nworld' // declare string, preserving escape chars

  echo $var             // paste the environment variable directly
  echo "$"var"          // format the name of an environment variable for " strings
  echo '$'var'          // format the environment variable for ' strings
  echo $$var            // paste the variable directly
  echo "$$"var"         // format the variable for " strings
  echo '$$'var'         // format the variable for ' strings

  VAR_ESCAPED :: "$'var"            // escape for inner ' string
  echo "$$$"VAR = '$$"VAR_ESCAPED'" // print name and value and escape for outer " string
```

## Operators
```c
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

## Dev
- Build with `odin run src -out:ice-debug.exe -- release`.

## Todo list (do we need any of these?)
- `FOO += " -arg"`, `FOO .= "-arg"`
- show <..ARGS> if command uses $$ARGS or $$REST_ARGS (and remove $$FIRST_ARG)
- allow comments on same line as a command
- builtin commands for cleaning dirs safely
- custom flags before `<runnable>` as `foo :: flag`
- ability to run substeps via `! step <..ARGS>`

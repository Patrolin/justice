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
- [Directories](#directories)

## Variables
```
MY_ECHO :: "echo"   // declare string constant
values := "foo bar" // set string variable
$var := "0.3"       // set environment variable

vars:                    // declare runnable
  echo hi                 # run command
  echo "values: $$values" # run command using a variable
  echo "var: $var"        # run command using an environment variable
  $$MY_ECHO $$values      # run command using variables
```
- `ice -env:<env_name> <runnable>` - run with env variables from `.env.<env_name>`
- `ice -p` - print env variables from `.env`
- `ice -p -env:<env_name>` - print env variables from `.env.<env_name>`

## Arguments
```c
args:
  /* Run command with positional arguments */
  echo $$ARGS
  Src :: arg
  odin build $$Src -o:size $$REST_ARGS
args-named: // ice args-named foo wav
  /* Run command with named arguments */
  FileName :: arg
  Extension :: arg
  ffmpeg -i songs/$$FileName.$$Extension songs/$$FileName.wav
args-multiline:
  /* Run long command with lots of arguments */
  CMD :: "echo hello
    world"
  $$CMD
```
- `ice` prints available arguments for each runnable

## Error codes
```
optional:
  ? exit 1     # Run command, and continue even if it fails */
  ?? exit 1    # Run command, supress stderr, and continue even if it fails */
  echo "Pass!"
  exit 1       # Run command, and stop if the return code is nonzero
  echo "Fail!" # never runs
```

## Terminal/OS
```c
print-terminal:
  if (TERM_POWERSHELL2) echo "pwsh"       # execute when user has powershell 2 (`pwsh`)
  if (TERM_POWERSHELL1) echo "powershell" # execute when user only has powershell 1 (`powershell`)
  if (TERM_SH) echo "sh"
print-os:
  OS := ""
  if (OS_WINDOWS) OS := "Windows"
  if (OS_LINUX) OS := "Linux"
  if (OS_MAC) OS := "Mac"
  if (OS_BSD) OS := "BSD"
  echo $$OS
```

## String formatting
```
Foo := "hello\n\"world\"" // evaluate \t\n\v\f\r\\, " is escaped as \"
Foo := 'hello\n''world''' // preserve \t\n\v\f\r, ' is escaped as ''

format-env-vars:
  $bar := "foo"
  echo $bar      # paste environment variable directly
  echo "$"bar"   # format the name of an environment variable for "" terminal strings
  echo '$'bar'   # format environment variable for '' terminal strings
format-vars:
  echo $$Foo     # paste variable directly
  echo "$$"Foo"  # format variable for "" terminal strings (escaping `"\)
  echo '$$'Foo'  # format variable for '' terminal strings (escaping ')
format-nested:
  Foo_escaped :: "$'Foo"           // escape for inner '' string
  echo "$$$"Foo = '$$"Foo_escaped'" # print name and escape for outer "" string
```

## Operators
```c
WORLD :: "world"

operators:
  /* string */
  Foo := "Hello, " + "$$WORLD" // concatenate strings
  Foo := "cmd" . "-arg -arg2"  // concatenate args (insert space between if there isn't one and both strings are not empty)
  echo "Foo: $$Foo"
  /* int */
  Bar := 1 + 1 // add
  Bar := 1 - 1 // subtract
  Bar := 1 & 3 // bitwise and
  Bar := 1 | 2 // bitwise or
  echo "Bar: $$Bar"
  /* int or string */
  Baz := OS_LINUX && OS_MAC // logical and (returns 0 or 1)
  Baz := OS_LINUX || OS_MAC // logical or (returns 0 or 1)
  Baz := !OS_WINDOWS        // logical not (returns 0 or 1)
  echo "Baz: $$Baz"
```
- NOTE: `0` and `""` are considered false.

## Directories
```c
pwd:
  /* Run in project root */
  if (OS_WINDOWS) PWD :: "$(pwd).Path"
  if (!OS_WINDOWS) PWD :: "$(pwd)"
  echo $$PWD
  /* Run in subdirectory */
  cd src
  echo $$PWD
  /* Run in project root again */
  cd /
  echo $$PWD
clean:
  ?? mkdir tmp
  echo "" > tmp/out.txt
  /* Safely delete files and directories under a subdirectory */
  cleandir tmp
```

## Dev
- Run with `odin run src -out:ice-debug.exe -- <runnable>`.
- Build with `odin run src -out:ice-debug.exe -- release`.

## Todo list (do we need any of these?)
- `#` comments outside of commands
- custom flags before `<runnable>` as `foo :: flag`
- integer arguments as `foo :: int_arg`
- running substeps as `! step <..ARGS>`

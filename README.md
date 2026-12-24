# ice
Ice is an OS-agnostic build system with basic scripting funcionality.

## Usage
Create a `.ice` file in your project root with some runnable options:
```
run:
  odin run src -out:ice-debug.exe -- $$ARGS
release:
  BUILD :: "odin build src -vet -o:speed"
  $$BUILD -out:ice.exe
  wsl sh -c "$$BUILD -out:ice-linux-x64"
```

- `ice` - print version and runnable options
- `ice <runnable>` - run the selected option
- `ice <runnable> <args>` - run the selected option with `ARGS :: "<args>"`
- `ice -env:<env_name> <runnable>` - run the selected option with env variables from the `.env.<env_name>` file
- `ice -p` - print variables from the default `.env` file
- `ice -p -env:<env_name>` - print variables from the `.env.<env_name>` file

## Features
```c
MY_ECHO :: "echo"   // declare string constant
values := "foo bar" // set string variable
$var := "0.3"       // set environment variable (implicitly passed to all subsequent commands)

bar:                      // declare runnable
  echo hi                 // run command
  echo "values: $$values" // run command using a variable
  echo "var: $var"        // run command using an environment variable
  $$MY_ECHO $$values      // run command using variables

  /* Run command with positional arguments */
  echo $$ARGS
  odin $$FIRST_ARG -o:size $$REST_ARGS

  /* Run command with named positional arguments */
  FileName :: arg
  Extension :: arg
  ffmpeg -i songs/$$FileName.$$Extension songs/$$FileName.wav

  /* Run command, and continue even if it fails */
  ? exit 1

  /* Switch based on OS */
  if (OS_WINDOWS) echo "Windows!"   // execute command only on Windows
  if (OS_LINUX) echo "Linux!"       // execute command only on Linux

  /* Switch based on terminal */
  if (TERM_POWERSHELL2) echo "Powershell 2!" // execute command only if user has powershell 2 (`pwsh`)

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
  BAZ :: "foo: " + "$$FOO" // concatenate two strings
```

## Dev
- Build with `odin run src -out:ice-debug.exe -- release`.

## Todo list (do we need any of these?)
- custom flags before `<runnable>` as `foo :: flag`
- Print error line on error
- builtin `EXE(string)` -> add ".exe" suffix on windows?
- ability to run substeps via `! step`
- builtin functions for cleaning dirs safely

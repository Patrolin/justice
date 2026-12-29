// bootstrap:
/* odin run src -out:ice-debug.exe -- release */
ODIN_FLAGS :: "-o:size"

MY_ECHO :: "echo"   // declare string constant
values := "foo bar" // set string variable
$var := "0.3"       // set environment variable

run:
  odin run src -out:ice-debug.exe -define:VERSION=debug $$ODIN_FLAGS -- $$ARGS
release:
  BUILD :: "odin build src -define:VERSION=$version -vet $$ODIN_FLAGS"
  $$BUILD -out:ice.exe
  wsl sh -c "$$BUILD -out:ice-linux-x64"
vars:                    // declare runnable
  echo hi                 # run command
  echo "values: $$values" # run command using a variable
  echo "var: $var"        # run command using an environment variable
  $$MY_ECHO $$values      # run command using variables
  MY_ECHO :: "cba" // Error: Cannot redeclare constant 'MY_ECHO'
vars-powershell:
  $foo :: "1"
  echo $foo
  $foo:bar :: "2"
  echo $foo:bar
args:
  // ice args src -define:FILE_PATH="songs/name with spaces.wav"
  // ice args src "-define:FILE_PATH=songs/name with spaces.wav"
  /* Run command with positional arguments */
  echo $$ARGS
  echo "odin build $$"FIRST_ARG -o:size $$"REST_ARGS"
args-named: // ice args-named foo wav
  /* Run command with named positional arguments */
  FileName :: arg
  Extension :: arg
  echo "$$FileName.$$Extension"
  Dest := "$$FileName" + "_$$Extension"
  echo $$Dest
args-multiline:
  /* Run long command with lots of arguments */
  CMD :: "echo hello
    world"
  $$CMD
env: // ice -env:example env
  echo $version
  echo $foo
  echo "$bar"
  echo "$baz"
optional:
  /* Run command, and continue even if it fails */
  ? ./fail.ps1
  echo "Pass!"
  /* Run command, and stop if the return code is nonzero */
  ./fail.ps1
  echo "Fail!" // never runs
print-terminal:
  if (TERM_POWERSHELL1) echo "Powershell v1"
  if (TERM_POWERSHELL2) echo "Powershell v2"
  if (TERM_SH) echo "sh"
print-os:
  echo "OS_WINDOWS: $$OS_WINDOWS, OS_LINUX: $$OS_LINUX, OS_MAC: $$OS_MAC, OS_BSD: $$OS_BSD"
  IS_UNIX :: OS_LINUX | OS_MAC || OS_BSD
  NOT_WINDOWS :: !OS_WINDOWS
  echo "OS_LINUX | OS_MAC || OS_BSD: $$IS_UNIX, !OS_WINDOWS: $$NOT_WINDOWS"
  if (OS_WINDOWS) echo "Windows!"
  if (OS_LINUX) echo "Linux!"
  if (IS_UNIX) echo "Unix!"
  if (!OS_WINDOWS) echo "Not Windows!"
print-generic:
  Foo := 1
  if Foo Foo := 2
  echo $$Foo
parsing:
  /* strings */
  FOO := "evaluate\nescapes
    Л"
  echo "$$FOO"
  FOO := 'preserve\nescapes
    Л'
  echo "$$FOO"
  /* integers */
  $FOO := 0
  echo "$FOO"
  $FOO := 1
  echo "$FOO"
  $BAR :: 123
  echo "$BAR"
  $BAZ :: -123
  echo "$BAZ"
formatting:
  // parsing
  FOO := "evaluate\nescapes"
  echo "$$FOO"
  FOO := 'preserve\nescapes'
  echo "$$FOO"
  // formatting
  $BAR := 'hello" $(pwd)'
  echo 'env-s: $BAR'
  echo "env-s: $"BAR"
  echo 'env-s: $'BAR'
  $BAR := "hello' $(pwd)"
  echo "env-D: $BAR"
  echo "env-D: $"BAR"
  echo 'env-D: $'BAR'
  FOO := 'hello" $(pwd)'
  echo 'var-s: $$FOO'
  echo "var-s: $$"FOO"
  echo 'var-s: $$'FOO'
  FOO := "hello' $(pwd)"
  echo "var-D: $$FOO"
  echo "var-D: $$"FOO"
  echo 'var-D: $$'FOO'
  $BAR := "e'v\"il"
  BAR_ESCAPED :: "$'BAR"
  echo "$$$"BAR = '$$"BAR_ESCAPED'"
operators-string:
  // TODO: test operators
  /* Concat args operator */
  FOO := "hello" . "world"
  echo "$$FOO"
  FOO := "hello " . "world"
  echo "$$FOO"
  FOO := "hello" . ""
  echo "$$FOO"
  FOO := "" . "world"
  echo "$$FOO"
  /* Error: Unsupported operator + between string(1) and int(1) */
  Baz := "1" + 2
operators-assign:
  Foo := "echo\n"
  Foo += " bar\n"
  Foo .= "baz"
  echo "$$Foo"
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

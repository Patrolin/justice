// bootstrap:
/* odin run src -out:ice-debug.exe -- release */
ODIN_FLAGS :: "-o:size"

run:
  odin run src -out:ice-debug.exe -define:VERSION=debug $$ODIN_FLAGS -- $$ARGS
release:
  BUILD :: "odin build src -define:VERSION=$version -vet $$ODIN_FLAGS"
  $$BUILD -out:ice.exe
  wsl sh -c "$$BUILD -out:ice-linux-x64"
test-optional:
  ? ./fail.ps1
  echo "continued"
  ./fail.ps1
  echo "--- UNREACHABLE ---"
test-multiline:
  INNER :: "hello\nworld"
  CMD :: "echo \"$$INNER\"\nbar"
  $$CMD
test-args: // ice test-args foo bar
  echo "ARGS: $$ARGS"
  echo "$$FIRST_ARG -- $$REST_ARGS"
test-args-spaces:
  // ice test-args-define -define:FILE_PATH="songs/name with spaces.wav"
  // ice test-args-define "-define:FILE_PATH=songs/name with spaces.wav"
  echo $$ARGS
test-pos-args: // ice test-pos-args Foo 16
  FileName :: arg
  Samplerate := arg
  Dest := "$$FileName" + "_$$Samplerate"
  echo $$Dest
  echo "$$FileName_$$Samplerate" // Error: Undeclared variable 'FileName_'
test-env: // ice test-env -env:example
  echo $version
  echo $foo
  echo "$bar"
  echo "$baz"
test-constant:
  x :: "1"
  x :: "$$x 2" // Error: Cannot redeclare constant 'x'
  echo "$$x"
test-variable:
  x := "1"
  x := "$$x 2" // redeclare to update the variable
  echo "$$x"
test-plus:
  Baz := "1" + 2 // Error: Unsupported operator + between string(1) and int(1)
test-unicode:
  echo "Л"
test-int:
  $FOO := 0
  echo "$FOO"
  $FOO := 1
  echo "$FOO"
  $BAR :: 123
  echo "$BAR"
  $BAZ :: -123
  echo "$BAZ"
test-string:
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
test-pwd:
  echo $(pwd).Path
  echo $PWD
  cd src
  echo $(pwd).Path
  echo $PWD
  cd /
  echo $(pwd).Path
  echo $PWD
test-powershell-vars:
  $foo :: "1"
  echo $foo
  $foo:bar :: "2"
  echo $foo:bar
test-os:
  echo "OS_WINDOWS: $$OS_WINDOWS, OS_LINUX: $$OS_LINUX, OS_MAC: $$OS_MAC, OS_BSD: $$OS_BSD"
  IS_UNIX :: OS_LINUX | OS_MAC || OS_BSD
  NOT_WINDOWS :: !OS_WINDOWS
  echo "OS_LINUX | OS_MAC || OS_BSD: $$IS_UNIX, !OS_WINDOWS: $$NOT_WINDOWS"
  if (OS_WINDOWS) echo "Windows!"
  if (OS_LINUX) echo "Linux!"
  if (IS_UNIX) echo "Unix!"
  if (!OS_WINDOWS) echo "Not Windows!"
test-terminal:
  if (TERM_POWERSHELL1) echo "Powershell v1"
  if (TERM_POWERSHELL2) echo "Powershell v2"
  if (TERM_SH) echo "sh"
test-generic-if:
  Foo := 1
  if Foo Foo := 2
  echo $$Foo
test-concat-args:
  FOO := "hello" . "world"
  echo "$$FOO"
  FOO := "hello " . "world"
  echo "$$FOO"
  FOO := "hello" . ""
  echo "$$FOO"
  FOO := "" . "world"
  echo "$$FOO"

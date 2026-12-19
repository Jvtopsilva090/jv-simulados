@echo off
setlocal
cd /d "%~dp0"
if not exist dist mkdir dist
if not defined ANDROID_HOME if exist I:\CodexTools\AndroidSdk set "ANDROID_HOME=I:\CodexTools\AndroidSdk"
if not defined GRADLE_USER_HOME if exist I:\CodexTools\GradleHome set "GRADLE_USER_HOME=I:\CodexTools\GradleHome"
if not defined JAVA_HOME if exist "C:\Program Files\Eclipse Adoptium\jdk-21.0.13.9-hotspot" set "JAVA_HOME=C:\Program Files\Eclipse Adoptium\jdk-21.0.13.9-hotspot"
if defined JAVA_HOME set "PATH=%JAVA_HOME%\bin;%PATH%"
set "FLUTTER=flutter"
where flutter >nul 2>nul
if errorlevel 1 if exist I:\CodexTools\flutter\bin\flutter.bat set "FLUTTER=I:\CodexTools\flutter\bin\flutter.bat"
for /f "tokens=2" %%V in ('findstr /b /c:"version:" pubspec.yaml') do set "VERSION=%%V"
for /f "tokens=1 delims=+" %%V in ("%VERSION%") do set "VERSION=%%V"
if not defined VERSION exit /b 1
echo RUNNING > dist\android-build.exit
call "%FLUTTER%" build apk --release > dist\android-build.log 2>&1
set "BUILD_RESULT=%ERRORLEVEL%"
if "%BUILD_RESULT%"=="0" (
  copy /Y build\app\outputs\flutter-apk\app-release.apk "dist\Simulados-v%VERSION%.apk" >> dist\android-build.log 2>&1
  if errorlevel 1 set "BUILD_RESULT=2"
)
echo %BUILD_RESULT% > dist\android-build.exit
exit /b %BUILD_RESULT%

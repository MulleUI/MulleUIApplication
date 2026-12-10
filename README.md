# MulleUIApplication

#### Part of [MulleUI](https://github.com/MulleUI) — UIKit-shaped modular GUI libraries for mulle-objc.

This library lays the ground work for window and event handling. It isn't tied
to any platform or graphics library. The `UIApplication` and `UIEvent` base
classes get fleshed out by MulleUIWindow and the platform wrappers
(MulleGLFW, MulleSDL).

Though technically dependent on MulleFoundationBase, the conceptual dependency
is MulleObjCLockingFoundation only. Especially not used are "NSArray" or
"NSString"




| Release Version                                       | Release Notes  | AI Documentation
|-------------------------------------------------------|----------------|---------------
| ![Mulle kybernetiK tag](https://img.shields.io/github/tag/MulleUI/MulleUIApplication.svg) [![Build Status](https://github.com/MulleUI/MulleUIApplication/workflows/CI/badge.svg)](//github.com/MulleUI/MulleUIApplication/actions) | [RELEASENOTES](RELEASENOTES.md) | [DeepWiki for MulleUIApplication](https://deepwiki.com/MulleUI/MulleUIApplication)




## Documentation & Guides

* [API Summary](asset/dox/api/toc)
* [Coder Guide](asset/howto/coder/mulle-ui-app-construction)
* [Debugger Guide](asset/howto/debugger/mulle-ui-application)
* [Verifier Guide](asset/howto/verifier/mulle-ui-application)

## Usage

Create an application, attach a window and run it:

``` objc
#import <MulleUIApplication/MulleUIApplication.h>

int  main( void)
{
   @autoreleasepool
   {
      UIApplication  *application;
      UIWindow       *window;

      application = [UIApplication sharedInstance];

      window = [UIWindow windowWithFrame:CGRectMake( 0.0, 0.0, 400.0, 400.0)];
      [application addWindow:window];

      return( [application runApp]);
   }
}
```

The `UIWindowStyle` options passed to the window control how it is
created and rendered:

|Enum | Description
|-----|---------------------------------------
|`UIWindowStyleNop` |  Sentinel value; use when no style bits are set to avoid default values.
|`UIWindowStyleResizable` |  Allows the user to resize the window by dragging edges/corners.
|`UIWindowStyleHidden` |  Window is created but not shown.
|`UIWindowStyleOffscreen` |  Renders offscreen with no visible desktop window. For pure offscreen use.
|`UIWindowStyleSingleBuffer` |  Uses single buffering instead of double buffering, no front/back buffer swap.
|`UIWindowStyleTransparent` |   Renders with a transparent background instead of opaque.
|`UIWindowStyleFloating` |   Window floats above other windows, not constrained by stacking order.
|`UIWindowStyleBare` | No window decorations like borders, title bar, close buttons etc are drawn.
|`UIWindowStylePlanes` |   Gives the window `UIWindowPlane`s (content, menu, tooltip, ...).
|`UIWindowStyleNoView` |   No `UIView` will be generated for the window.
|`UIWindowStyleAntiAlias` |   Enables antialiasing (nanovg or GLFW). On by default via `UIWindowStyleMaskDefault`.
|`UIWindowStyleForceEdgeAntiAlias` |   Forces software EdgeAA regardless of platform.
|`UIWindowStyleStencilStrokes` |   Enables stencil buffer usage for stroke shapes without fill.
|`UIWindowStyleClearType` |   Enables ClearType subpixel antialiasing.
|`UIWindowStyleRetained` |   Retains rendered contents between frames for resize performance. Uses a separate render thread.
|`UIWindowStyleRetainedOnMainThread` |   Retained rendering occurs on main thread instead of a separate render thread.
|`UIWindowOpenGLCoreProfile` |  Requests OpenGL Core profile context instead of Compatibility.
|`UIWindowOpenGLForward` |   Requests forward-compatible OpenGL context for future compatibility.
|`UIWindowOpenGLLibraryFallback` | Fallback to system OpenGL library if custom OpenGL fails.
|`UIWindowOpenGLDeprecated` |   Includes deprecated OpenGL features in context.

## Build the demo

The `demo/` folder is a [mulle-sde](https://mulle-sde.github.io/) project:

``` sh
cd demo
mulle-sde craft
```


### You are here

![Overview](overview.dot.svg)





## Add





### Add MulleUIApplication as a cmake subproject

In your code include its header:

``` c
#include <MulleUIApplication/MulleUIApplication.h>
```

Add MulleUIApplication and its dependencies to your `CMakeLists.txt` with
[FetchContent](https://cmake.org/cmake/help/latest/module/FetchContent.html):

``` cmake
include( FetchContent)

include_directories( SYSTEM "${CMAKE_BINARY_DIR}/include")

set( STDTHREADS_TAG "master" CACHE STRING "branch or tag to fetch stdthreads from")

FetchContent_Declare( STDTHREADS
   GIT_REPOSITORY 
   GIT_TAG        "${STDTHREADS_TAG}")
FetchContent_MakeAvailable( STDTHREADS)

set( PTHREAD_TAG "master" CACHE STRING "branch or tag to fetch pthread from")

FetchContent_Declare( PTHREAD
   GIT_REPOSITORY 
   GIT_TAG        "${PTHREAD_TAG}")
FetchContent_MakeAvailable( PTHREAD)

set( MULLE__CORE_TAG "master" CACHE STRING "branch or tag to fetch mulle-core from")

FetchContent_Declare( MULLE__CORE
   GIT_REPOSITORY https://github.com/mulle-core/mulle-core.git
   GIT_TAG        "${MULLE__CORE_TAG}")
FetchContent_MakeAvailable( MULLE__CORE)

set( MULLE__CORE__ALL__LOAD_TAG "master" CACHE STRING "branch or tag to fetch mulle-core-all-load from")

FetchContent_Declare( MULLE__CORE__ALL__LOAD
   GIT_REPOSITORY https://github.com/mulle-core/mulle-core-all-load.git
   GIT_TAG        "${MULLE__CORE__ALL__LOAD_TAG}")
FetchContent_MakeAvailable( MULLE__CORE__ALL__LOAD)

set( MULLE__OBJC__RUNTIME_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-runtime from")

FetchContent_Declare( MULLE__OBJC__RUNTIME
   GIT_REPOSITORY https://github.com/mulle-objc/mulle-objc-runtime.git
   GIT_TAG        "${MULLE__OBJC__RUNTIME_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__RUNTIME)

set( MULLE__OBJC__DEBUG_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-debug from")

FetchContent_Declare( MULLE__OBJC__DEBUG
   GIT_REPOSITORY https://github.com/mulle-objc/mulle-objc-debug.git
   GIT_TAG        "${MULLE__OBJC__DEBUG_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__DEBUG)

set( MULLE__OBJC__CC_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-cc from")

FetchContent_Declare( MULLE__OBJC__CC
   GIT_REPOSITORY https://github.com/mulle-cc/mulle-objc-cc.git
   GIT_TAG        "${MULLE__OBJC__CC_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__CC)

set( MULLEOBJC_TAG "master" CACHE STRING "branch or tag to fetch MulleObjC from")

FetchContent_Declare( MULLEOBJC
   GIT_REPOSITORY https://github.com/mulle-objc/MulleObjC.git
   GIT_TAG        "${MULLEOBJC_TAG}")
FetchContent_MakeAvailable( MULLEOBJC)

set( MULLEOBJCTIMEFOUNDATION_TAG "master" CACHE STRING "branch or tag to fetch MulleObjCTimeFoundation from")

FetchContent_Declare( MULLEOBJCTIMEFOUNDATION
   GIT_REPOSITORY https://github.com/MulleFoundation/MulleObjCTimeFoundation.git
   GIT_TAG        "${MULLEOBJCTIMEFOUNDATION_TAG}")
FetchContent_MakeAvailable( MULLEOBJCTIMEFOUNDATION)

set( ZLIB_TAG "master" CACHE STRING "branch or tag to fetch zlib from")

FetchContent_Declare( ZLIB
   GIT_REPOSITORY https://github.com/madler/zlib.git
   GIT_TAG        "${ZLIB_TAG}")
FetchContent_MakeAvailable( ZLIB)

set( MULLE__GFX_TAG "master" CACHE STRING "branch or tag to fetch mulle-gfx from")

FetchContent_Declare( MULLE__GFX
   GIT_REPOSITORY https://github.com/mulle-gfx/mulle-gfx.git
   GIT_TAG        "${MULLE__GFX_TAG}")
FetchContent_MakeAvailable( MULLE__GFX)

set( MULLEUIBASE_TAG "master" CACHE STRING "branch or tag to fetch MulleUIBase from")

FetchContent_Declare( MULLEUIBASE
   GIT_REPOSITORY https://github.com/MulleUI/MulleUIBase.git
   GIT_TAG        "${MULLEUIBASE_TAG}")
FetchContent_MakeAvailable( MULLEUIBASE)

set( MULLE__OBJC__TOOLS_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-tools from")

FetchContent_Declare( MULLE__OBJC__TOOLS
   GIT_REPOSITORY https://github.com/mulle-objc/mulle-objc-tools.git
   GIT_TAG        "${MULLE__OBJC__TOOLS_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__TOOLS)

set( MULLEUIAPPLICATION_TAG "master" CACHE STRING "branch or tag to fetch MulleUIApplication from")

FetchContent_Declare( MULLEUIAPPLICATION
   GIT_REPOSITORY https://github.com/MulleUI/MulleUIApplication.git
   GIT_TAG        "${MULLEUIAPPLICATION_TAG}")
FetchContent_MakeAvailable( MULLEUIAPPLICATION)

target_link_libraries( ${PROJECT_NAME} PUBLIC MulleUIApplication)
```

Or add to your mulle-sde project with:

``` sh
mulle-sde add github:MulleUI/MulleUIApplication
```

## Install

Use [mulle-sde](https://mulle-sde.github.io/) to build and install MulleUIApplication and all dependencies:

``` sh
mulle-sde install --prefix /usr/local \
   https://github.com/MulleUI/MulleUIApplication/archive/latest.tar.gz
```

### Manual Installation

Install the requirements:

| Requirements                                 | Description
|----------------------------------------------|-----------------------
| [MulleObjCTimeFoundation](https://github.com/MulleFoundation/MulleObjCTimeFoundation)             | 💰 MulleObjCTimeFoundation provides time classes
| [MulleUIBase](https://github.com/MulleUI/MulleUIBase)             | Part of [MulleUI](https://github.com/MulleUI) — UIKit-shaped modular GUI libraries for mulle-objc.
| [mulle-objc-tools](https://github.com/mulle-objc/mulle-objc-tools)             | 📒 Lists mulle-objc runtime information contained in executables.

Download the latest [tar](https://github.com/MulleUI/MulleUIApplication/archive/refs/tags/latest.tar.gz) or [zip](https://github.com/MulleUI/MulleUIApplication/archive/refs/tags/latest.zip) archive and unpack it.

Install **MulleUIApplication** into `/usr/local` with [cmake](https://cmake.org):

``` sh
PREFIX_DIR="/usr/local"
cmake -B build                               \
      -DMULLE_SDK_PATH="${PREFIX_DIR}"       \
      -DCMAKE_INSTALL_PREFIX="${PREFIX_DIR}" \
      -DCMAKE_PREFIX_PATH="${PREFIX_DIR}"    \
      -DCMAKE_BUILD_TYPE=Release &&
cmake --build build --config Release &&
cmake --install build --config Release
```


## Author

[Nat!](https://mulle-kybernetik.com/weblog) for Mulle kybernetiK  




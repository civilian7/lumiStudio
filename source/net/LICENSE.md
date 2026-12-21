# License of source/net

The units in this folder derive from [Delphi-Cross-Socket](https://github.com/winddriver/Delphi-Cross-Socket) by WiNDDRiVER and are licensed under LGPL-3.0. The full text is in `docs/licenses/delphi-cross-socket-LGPL-3.0.txt`. The rest of the platform is MIT (see the `LICENSE` file at the repository root).

## Static linking

An application that links the network packages (`net.fpl`, `nettls.fpl`, `nethttp.fpl`, `netserver.fpl`, `netapiclient.fpl`) as runtime packages meets the LGPL by that alone. An application built without runtime packages (`runtimePackages: false`) that uses `Net.*` links this code statically. LGPL-3.0 has no static-linking exception, so you must then let users relink the application with a modified version of these units, for example by shipping the object files or the application's sources.

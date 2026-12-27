# License of source/net

The units in this folder derive from [Delphi-Cross-Socket](https://github.com/winddriver/Delphi-Cross-Socket) by WiNDDRiVER and are licensed under LGPL-3.0. The full text is in `docs/licenses/delphi-cross-socket-LGPL-3.0.txt`. The rest of the platform is MIT (see the `LICENSE` file at the repository root).

## Static linking

An application that links the network packages (`net.fpl`, `nettls.fpl`, `nethttp.fpl`, `netserver.fpl`, `netapiclient.fpl`) as runtime packages meets the LGPL by that alone. An application built without runtime packages (`runtimePackages: false`) that uses `Net.*` links this code statically. LGPL-3.0 has no static-linking exception, so you must then let users relink the application with a modified version of these units, for example by shipping the object files or the application's sources.

## Winsock declarations

`Net.Winsock2.pas`, `Net.Wship6.pas` and `Net.Winsock.inc` came with Delphi-Cross-Socket, which took them from [Indy (Internet Direct)](https://github.com/IndySockets/Indy), copyright (c) 1993-2005 Chad Z. Hower and the Indy Pit Crew, and were changed since. Indy is offered under the Mozilla Public License 1.1 or the Indy Modified BSD License; the text of the latter is in `docs/licenses/indy-BSD.txt`.

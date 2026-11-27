package com.nxg.openclawproot;

// Runs one shell command inside the Shizuku privileged process.
// Returns a JSON object: {"stdout": "...", "stderr": "...", "exitCode": 0}.
// The Dart side runs the danger blocklist before every call; this service
// trusts its own app process and runs what it is given.
interface IShizukuCommandService {
    String executeCommand(String command);
}

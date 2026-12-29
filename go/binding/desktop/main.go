package main

// #include <stdlib.h>
import "C"

import (
	"encoding/json"
	"server"
	"unsafe"
)

//export Start
func Start(mcfg *C.char) (int, *C.char) {
	if mcfg == nil {
		return 0, C.CString("missing config")
	}

	var config server.Config
	if err := json.Unmarshal([]byte(C.GoString(mcfg)), &config); err != nil {
		return 0, C.CString("invalid config JSON: " + err.Error())
	}

	port, err := server.Start(&config)
	if err != nil {
		return 0, C.CString(err.Error())
	}
	return port, nil
}

// FreeStartError releases Start's error in the same runtime that allocated it.
//
//export FreeStartError
func FreeStartError(message *C.char) {
	C.free(unsafe.Pointer(message))
}

func main() {}

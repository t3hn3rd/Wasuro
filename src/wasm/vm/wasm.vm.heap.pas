unit wasm.vm.heap;

interface

uses
    {$IFNDEF WASURO_EXTERNAL_HEAP}
    lmemorymanager,
    {$ENDIF}
    wasm.types.builtin;

{$IFDEF WASURO_EXTERNAL_HEAP}
type
    TWASMHeapAlloc = function(size : TWASMUInt32) : TWASMVoid;
    TWASMHeapCopy = procedure(source, destination : TWASMVoid; size : TWASMUInt32);
    TWASMHeapFree = procedure(area : TWASMVoid);

{ FPC requires these symbols in the interface to inline across units.
  Configure them through wasm_register_heap. }
var
    AllocHook : TWASMHeapAlloc;
    CopyHook  : TWASMHeapCopy;
    FreeHook  : TWASMHeapFree;

{ Register once before any runtime allocation. Callbacks must stay valid for
  the lifetime of the runtime. Allocation must provide usable storage or
  handle exhaustion in the host. Copy receives non-overlapping ranges. }
function register(allocate : TWASMHeapAlloc; copyBytes : TWASMHeapCopy; release : TWASMHeapFree) : TWASMBoolean;
{$ENDIF}

function ready : TWASMBoolean; inline;
function alloc(size : TWASMUInt32) : TWASMVoid; inline;
function alloc_zeroed(size : TWASMUInt32) : TWASMVoid;
procedure free(area : TWASMVoid); inline;
procedure copy(source, destination : TWASMVoid; size : TWASMUInt32); inline;

implementation

function ready : TWASMBoolean;
begin
    {$IFDEF WASURO_EXTERNAL_HEAP}
    ready := (AllocHook <> nil) and (CopyHook <> nil) and (FreeHook <> nil);
    {$ELSE}
    ready := true;
    {$ENDIF}
end;

{$IFDEF WASURO_EXTERNAL_HEAP}
function register(allocate : TWASMHeapAlloc; copyBytes : TWASMHeapCopy; release : TWASMHeapFree) : TWASMBoolean;
begin
    register := false;
    if ready or (allocate = nil) or (copyBytes = nil) or (release = nil) then
        exit;
    AllocHook := allocate;
    CopyHook := copyBytes;
    FreeHook := release;
    register := true;
end;
{$ENDIF}

function alloc(size : TWASMUInt32) : TWASMVoid;
begin
    {$IFDEF WASURO_EXTERNAL_HEAP}
    alloc := AllocHook(size);
    {$ELSE}
    alloc := lmemorymanager.kalloc(size);
    {$ENDIF}
end;

function alloc_zeroed(size : TWASMUInt32) : TWASMVoid;
var
    data : TWASMPUInt8;
    i    : TWASMUInt32;
begin
    data := TWASMPUInt8(alloc(size));
    if (data <> nil) and (size <> 0) then
        for i := 0 to size - 1 do
            data[i] := 0;
    alloc_zeroed := TWASMVoid(data);
end;

procedure free(area : TWASMVoid);
begin
    {$IFDEF WASURO_EXTERNAL_HEAP}
    FreeHook(area);
    {$ELSE}
    lmemorymanager.kfree(area);
    {$ENDIF}
end;

procedure copy(source, destination : TWASMVoid; size : TWASMUInt32);
{$IFNDEF WASURO_EXTERNAL_HEAP}
var
    i : TWASMUInt32;

{$ENDIF}
begin
    if size = 0 then exit;
    {$IFDEF WASURO_EXTERNAL_HEAP}
    CopyHook(source, destination, size);
    {$ELSE}
    for i := 0 to size - 1 do
        TWASMPUInt8(destination)[i] := TWASMPUInt8(source)[i];
    {$ENDIF}
end;

end.

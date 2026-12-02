unit wasm.wasi.registry;
{ Per-context host function registry with dynamic growth.
  Registry types (TWASMHostFuncEntry, TWASMHostFuncRegistry) are
  defined in wasm.types.context. Each TWASMProcessContext owns its
  own registry with no fixed upper limit. }

interface

uses
    wasm.types.builtin,
    wasm.types.context,
    wasm.types.sections;

const
    REGISTRY_INITIAL_CAPACITY = 16;

procedure init_registry(ctx : PWASMProcessContext);

procedure register_host_func(ctx : PWASMProcessContext;
                             module_name, field_name : TWASMPChar;
                             callback : TWASMHostFunc);

procedure register_host_func_checked(ctx : PWASMProcessContext; module_name, field_name : TWASMPChar; callback : TWASMHostFunc; signature : PWASMType);

procedure resolve_imports(ctx : PWASMProcessContext);

function  count_func_imports(ctx : PWASMProcessContext) : TWASMUInt32;

implementation

uses
    wasm.vm.heap, wasm.vm.io, wasm.types.values;

{ Compare two null-terminated strings. Returns true if equal. }
function str_eq(a, b : TWASMPChar) : TWASMBoolean;
var
    i : TWASMUInt32;
begin
    i := 0;
    while true do begin
        if a[i] <> b[i] then begin
            str_eq := false;
            exit;
        end;
        if a[i] = #0 then begin
            str_eq := true;
            exit;
        end;
        Inc(i);
    end;
    str_eq := false;
end;

procedure init_registry(ctx : PWASMProcessContext);
begin
    ctx^.HostFuncRegistry.Count := 0;
    ctx^.HostFuncRegistry.Capacity := REGISTRY_INITIAL_CAPACITY;
    ctx^.HostFuncRegistry.Entries :=
        PWASMHostFuncEntry(wasm.vm.heap.alloc(sizeof(TWASMHostFuncEntry) * REGISTRY_INITIAL_CAPACITY));
end;

{ Grow the registry capacity by doubling }
procedure grow_registry(ctx : PWASMProcessContext);
var
    newCap : TWASMUInt32;
    newBuf : PWASMHostFuncEntry;
    i      : TWASMUInt32;
begin
    newCap := ctx^.HostFuncRegistry.Capacity * 2;
    newBuf := PWASMHostFuncEntry(wasm.vm.heap.alloc(sizeof(TWASMHostFuncEntry) * newCap));
    for i := 0 to ctx^.HostFuncRegistry.Count - 1 do
        newBuf[i] := ctx^.HostFuncRegistry.Entries[i];
    wasm.vm.heap.free(TWASMVoid(ctx^.HostFuncRegistry.Entries));
    ctx^.HostFuncRegistry.Entries := newBuf;
    ctx^.HostFuncRegistry.Capacity := newCap;
end;

procedure add_host_func(ctx : PWASMProcessContext; module_name, field_name : TWASMPChar; callback : TWASMHostFunc; signature : PWASMType);
begin
    { Lazily initialize if never set up }
    if ctx^.HostFuncRegistry.Entries = nil then
        init_registry(ctx);

    { Grow if at capacity }
    if ctx^.HostFuncRegistry.Count >= ctx^.HostFuncRegistry.Capacity then
        grow_registry(ctx);

    ctx^.HostFuncRegistry.Entries[ctx^.HostFuncRegistry.Count].ModuleName := module_name;
    ctx^.HostFuncRegistry.Entries[ctx^.HostFuncRegistry.Count].FieldName  := field_name;
    ctx^.HostFuncRegistry.Entries[ctx^.HostFuncRegistry.Count].Callback   := callback;
    ctx^.HostFuncRegistry.Entries[ctx^.HostFuncRegistry.Count].Signature := signature;
    Inc(ctx^.HostFuncRegistry.Count);
end;

procedure register_host_func(ctx : PWASMProcessContext; module_name, field_name : TWASMPChar; callback : TWASMHostFunc);
begin
    add_host_func(ctx, module_name, field_name, callback, nil);
end;

procedure register_host_func_checked(ctx : PWASMProcessContext; module_name, field_name : TWASMPChar; callback : TWASMHostFunc; signature : PWASMType);
begin
    if signature = nil then exit;
    add_host_func(ctx, module_name, field_name, callback, signature);
end;

function count_func_imports(ctx : PWASMProcessContext) : TWASMUInt32;
var
    i, count : TWASMUInt32;
begin
    count := 0;
    if ctx^.Sections.ImportSection <> nil then begin
        for i := 0 to ctx^.Sections.ImportSection^.ImportCount - 1 do begin
            if ctx^.Sections.ImportSection^.Entries[i].Desc.Kind = $00 then
                Inc(count);
        end;
    end;
    count_func_imports := count;
end;

{ Find a matching registry entry for the given module+field name.
  Returns the index, or $FFFFFFFF if not found. }
function find_in_registry(ctx : PWASMProcessContext;
                          module_name, field_name : TWASMPChar) : TWASMUInt32;
var
    i : TWASMUInt32;
begin
    if ctx^.HostFuncRegistry.Count = 0 then begin
        find_in_registry := $FFFFFFFF;
        exit;
    end;
    for i := 0 to ctx^.HostFuncRegistry.Count - 1 do begin
        if str_eq(ctx^.HostFuncRegistry.Entries[i].ModuleName, module_name) and
           str_eq(ctx^.HostFuncRegistry.Entries[i].FieldName, field_name) then begin
            find_in_registry := i;
            exit;
        end;
    end;
    find_in_registry := $FFFFFFFF;
end;

function value_types_match(actual, expected : PWASMParam; count : TWASMUInt32) : TWASMBoolean;
var
    i : TWASMUInt32;
begin
    if count = 0 then exit(true);
    if (actual = nil) or (expected = nil) then exit(false);
    for i := 0 to count - 1 do
        if actual[i].ValueType <> expected[i].ValueType then exit(false);
    value_types_match := true;
end;

function signature_matches(types : PWASMTypeSection; index : TWASMUInt32; expected : PWASMType) : TWASMBoolean;
var
    actual : PWASMType;
begin
    if expected = nil then exit(true);
    if types = nil then exit(false);
    if (index >= types^.TypeCount) or (types^.Types = nil) then exit(false);
    actual := @types^.Types[index];
    if (actual^._type <> $60) or (expected^._type <> $60) then exit(false);
    if (actual^.ParamCount <> expected^.ParamCount) or
       (actual^.ReturnCount <> expected^.ReturnCount) then exit(false);
    signature_matches :=
        value_types_match(actual^.ParamTypes, expected^.ParamTypes, actual^.ParamCount) and
        value_types_match(actual^.ReturnTypes, expected^.ReturnTypes, actual^.ReturnCount);
end;

procedure resolve_imports(ctx : PWASMProcessContext);
var
    i, func_idx, reg_idx, numFuncImports : TWASMUInt32;
begin
    numFuncImports := count_func_imports(ctx);

    if ctx^.ResolvedImports.Imports <> nil then
        wasm.vm.heap.free(TWASMVoid(ctx^.ResolvedImports.Imports));
    ctx^.ResolvedImports.Count := numFuncImports;

    if numFuncImports = 0 then begin
        ctx^.ResolvedImports.Imports := nil;
        exit;
    end;

    ctx^.ResolvedImports.Imports :=
        PWASMResolvedImport(wasm.vm.heap.alloc(sizeof(TWASMResolvedImport) * numFuncImports));

    { Scan imports, picking out Kind=$00 in order }
    func_idx := 0;
    for i := 0 to ctx^.Sections.ImportSection^.ImportCount - 1 do begin
        if ctx^.Sections.ImportSection^.Entries[i].Desc.Kind = $00 then begin
            ctx^.ResolvedImports.Imports[func_idx].ModuleName :=
                ctx^.Sections.ImportSection^.Entries[i].ModuleName;
            ctx^.ResolvedImports.Imports[func_idx].FieldName :=
                ctx^.Sections.ImportSection^.Entries[i].FieldName;

            reg_idx := find_in_registry(ctx,
                ctx^.Sections.ImportSection^.Entries[i].ModuleName,
                ctx^.Sections.ImportSection^.Entries[i].FieldName);

            if reg_idx <> $FFFFFFFF then
                if not signature_matches(ctx^.Sections.TypeSection,
                    ctx^.Sections.ImportSection^.Entries[i].Desc.TypeIndex,
                    ctx^.HostFuncRegistry.Entries[reg_idx].Signature) then
                    reg_idx := $FFFFFFFF;

            if reg_idx <> $FFFFFFFF then begin
                ctx^.ResolvedImports.Imports[func_idx].IsResolved := true;
                ctx^.ResolvedImports.Imports[func_idx].Callback :=
                    ctx^.HostFuncRegistry.Entries[reg_idx].Callback;
                {$IFDEF WASURO_DEBUG_OUTPUT}
                wasm.vm.io.writestring('[wasm.wasi.registry] Resolved import: ');
                wasm.vm.io.writestring(ctx^.Sections.ImportSection^.Entries[i].ModuleName);
                wasm.vm.io.writestring(':');
                wasm.vm.io.writestringln(ctx^.Sections.ImportSection^.Entries[i].FieldName);
                {$ENDIF}
            end else begin
                ctx^.ResolvedImports.Imports[func_idx].IsResolved := false;
                ctx^.ResolvedImports.Imports[func_idx].Callback := nil;
                {$IFDEF WASURO_DEBUG_OUTPUT}
                wasm.vm.io.writestring('[wasm.wasi.registry] Unresolved import: ');
                wasm.vm.io.writestring(ctx^.Sections.ImportSection^.Entries[i].ModuleName);
                wasm.vm.io.writestring(':');
                wasm.vm.io.writestringln(ctx^.Sections.ImportSection^.Entries[i].FieldName);
                {$ENDIF}
            end;

            Inc(func_idx);
        end;
    end;
end;

end.

unit wasm.vm.cleanup;

interface

uses
    wasm.types.context,
    wasm.types.values;

function alloc_locals(ctx : PWASMProcessContext) : PWASMLocals;
procedure release_current_locals(ctx : PWASMProcessContext);
procedure destroy_context(ctx : PWASMProcessContext);

implementation

uses
    wasm.types.builtin,
    wasm.types.heap,
    wasm.types.sections,
    wasm.vm.heap;

function alloc_locals(ctx : PWASMProcessContext) : PWASMLocals;
var
    frame : PWASMOwnedLocals;
begin
    frame := PWASMOwnedLocals(wasm.vm.heap.alloc(sizeof(TWASMOwnedLocals)));
    frame^.Locals.Locals := nil;
    frame^.Next := ctx^.OwnedLocals;
    ctx^.OwnedLocals := frame;
    alloc_locals := @frame^.Locals;
end;

procedure release_owned_locals(ctx : PWASMProcessContext);
var
    frame : PWASMOwnedLocals;
begin
    frame := ctx^.OwnedLocals;
    ctx^.OwnedLocals := frame^.Next;
    if frame^.Locals.Locals <> nil then
        wasm.vm.heap.free(TWASMVoid(frame^.Locals.Locals));
    wasm.vm.heap.free(TWASMVoid(frame));
end;

procedure release_current_locals(ctx : PWASMProcessContext);
begin
    if ctx^.OwnedLocals = nil then exit;
    if ctx^.ExecutionState.Locals = @ctx^.OwnedLocals^.Locals then
        release_owned_locals(ctx);
end;


{ ---- Heap teardown ---- }

procedure freeHeap(heap : PWasmHeap);
var
    i : TWASMUInt32;
begin
    if heap = nil then exit;
    if heap^.Memory <> nil then begin
        for i := 1 to heap^.PageCount do begin
            if heap^.Memory[i - 1] <> nil then
                wasm.vm.heap.free(TWASMVoid(heap^.Memory[i - 1]));
        end;
        wasm.vm.heap.free(TWASMVoid(heap^.Memory));
    end;
    wasm.vm.heap.free(TWASMVoid(heap));
end;

{ ---- Stack teardown ---- }

procedure freeStack(stack : PWASMStack);
begin
    if stack = nil then exit;
    if stack^.Entries <> nil then
        wasm.vm.heap.free(TWASMVoid(stack^.Entries));
    wasm.vm.heap.free(TWASMVoid(stack));
end;

{ ---- Globals teardown ---- }

procedure freeGlobals(globals : PWASMGlobals);
begin
    if globals = nil then exit;
    if globals^.Globals <> nil then
        wasm.vm.heap.free(TWASMVoid(globals^.Globals));
    wasm.vm.heap.free(TWASMVoid(globals));
end;

{ ---- Tables teardown ---- }

procedure freeTables(tables : PWASMTables);
var
    i : TWASMUInt32;
begin
    if tables = nil then exit;
    if tables^.Tables <> nil then begin
        for i := 1 to tables^.TableCount do begin
            if tables^.Tables[i - 1].Elements <> nil then
                wasm.vm.heap.free(TWASMVoid(tables^.Tables[i - 1].Elements));
        end;
        wasm.vm.heap.free(TWASMVoid(tables^.Tables));
    end;
    wasm.vm.heap.free(TWASMVoid(tables));
end;

{ ---- Data segments teardown ---- }

procedure freeDataSegments(ds : PWASMDataSegments);
var
    i : TWASMUInt32;
begin
    if ds = nil then exit;
    if ds^.Segments <> nil then begin
        for i := 1 to ds^.SegmentCount do begin
            if ds^.Segments[i - 1].Data <> nil then
                wasm.vm.heap.free(TWASMVoid(ds^.Segments[i - 1].Data));
        end;
        wasm.vm.heap.free(TWASMVoid(ds^.Segments));
    end;
    wasm.vm.heap.free(TWASMVoid(ds));
end;

{ ---- Element segments teardown ---- }

procedure freeElementSegments(es : PWASMElementSegments);
var
    i : TWASMUInt32;
begin
    if es = nil then exit;
    if es^.Segments <> nil then begin
        for i := 1 to es^.SegmentCount do begin
            if es^.Segments[i - 1].FuncIndices <> nil then
                wasm.vm.heap.free(TWASMVoid(es^.Segments[i - 1].FuncIndices));
        end;
        wasm.vm.heap.free(TWASMVoid(es^.Segments));
    end;
    wasm.vm.heap.free(TWASMVoid(es));
end;

{ ---- Type section teardown ---- }

procedure freeTypeSection(ts : PWASMTypeSection);
var
    i : TWASMUInt32;
begin
    if ts = nil then exit;
    if ts^.Types <> nil then begin
        for i := 1 to ts^.TypeCount do begin
            if ts^.Types[i - 1].ParamTypes <> nil then
                wasm.vm.heap.free(TWASMVoid(ts^.Types[i - 1].ParamTypes));
            if ts^.Types[i - 1].ReturnTypes <> nil then
                wasm.vm.heap.free(TWASMVoid(ts^.Types[i - 1].ReturnTypes));
        end;
        wasm.vm.heap.free(TWASMVoid(ts^.Types));
    end;
    wasm.vm.heap.free(TWASMVoid(ts));
end;

{ ---- Import section teardown ---- }

procedure freeImportSection(is_ : PWASMImportSection);
var
    i : TWASMUInt32;
begin
    if is_ = nil then exit;
    if is_^.Entries <> nil then begin
        for i := 1 to is_^.ImportCount do begin
            if is_^.Entries[i - 1].ModuleName <> nil then
                wasm.vm.heap.free(TWASMVoid(is_^.Entries[i - 1].ModuleName));
            if is_^.Entries[i - 1].FieldName <> nil then
                wasm.vm.heap.free(TWASMVoid(is_^.Entries[i - 1].FieldName));
        end;
        wasm.vm.heap.free(TWASMVoid(is_^.Entries));
    end;
    wasm.vm.heap.free(TWASMVoid(is_));
end;

{ ---- Function section teardown ---- }

procedure freeFunctionSection(fs : PWASMFunctionSection);
begin
    if fs = nil then exit;
    if fs^.Functions <> nil then
        wasm.vm.heap.free(TWASMVoid(fs^.Functions));
    wasm.vm.heap.free(TWASMVoid(fs));
end;

{ ---- Export section teardown ---- }

procedure freeExportSection(es : PWASMExportSection);
var
    i : TWASMUInt32;
begin
    if es = nil then exit;
    if es^.Entries <> nil then begin
        for i := 1 to es^.ExportCount do begin
            if es^.Entries[i - 1].Name <> nil then
                wasm.vm.heap.free(TWASMVoid(es^.Entries[i - 1].Name));
        end;
        wasm.vm.heap.free(TWASMVoid(es^.Entries));
    end;
    wasm.vm.heap.free(TWASMVoid(es));
end;

{ ---- Code section teardown ---- }

procedure freeCodeSection(cs : PWASMCodeSection);
var
    i : TWASMUInt32;
begin
    if cs = nil then exit;
    if cs^.Entries <> nil then begin
        for i := 1 to cs^.CodeCount do begin
            if cs^.Entries[i - 1].Code <> nil then
                wasm.vm.heap.free(TWASMVoid(cs^.Entries[i - 1].Code));
            if cs^.Entries[i - 1].Locals.Locals <> nil then
                wasm.vm.heap.free(TWASMVoid(cs^.Entries[i - 1].Locals.Locals));
        end;
        wasm.vm.heap.free(TWASMVoid(cs^.Entries));
    end;
    wasm.vm.heap.free(TWASMVoid(cs));
end;

{ ---- Memory section teardown ---- }

procedure freeMemorySection(ms : PWASMMemorySection);
begin
    if ms = nil then exit;
    if ms^.Memories <> nil then
        wasm.vm.heap.free(TWASMVoid(ms^.Memories));
    wasm.vm.heap.free(TWASMVoid(ms));
end;

procedure destroy_context(ctx : PWASMProcessContext);
begin
    if ctx = nil then exit;
    while ctx^.OwnedLocals <> nil do
        release_owned_locals(ctx);

    freeHeap(ctx^.ExecutionState.Memory);
    freeStack(ctx^.ExecutionState.Operand_Stack);
    freeStack(ctx^.ExecutionState.Control_Stack);
    freeGlobals(ctx^.ExecutionState.Globals);
    freeTables(ctx^.ExecutionState.Tables);
    freeDataSegments(ctx^.ExecutionState.DataSegments);
    freeElementSegments(ctx^.ExecutionState.ElementSegments);
    if ctx^.ExecutionState.Code <> nil then
        wasm.vm.heap.free(TWASMVoid(ctx^.ExecutionState.Code));

    if ctx^.ResolvedImports.Imports <> nil then
        wasm.vm.heap.free(TWASMVoid(ctx^.ResolvedImports.Imports));
    if ctx^.HostFuncRegistry.Entries <> nil then
        wasm.vm.heap.free(TWASMVoid(ctx^.HostFuncRegistry.Entries));
    freeTypeSection(ctx^.Sections.TypeSection);
    freeImportSection(ctx^.Sections.ImportSection);
    freeFunctionSection(ctx^.Sections.FunctionSection);
    freeExportSection(ctx^.Sections.ExportSection);
    freeCodeSection(ctx^.Sections.CodeSection);
    freeMemorySection(ctx^.Sections.MemorySection);
    wasm.vm.heap.free(TWASMVoid(ctx));
end;

end.

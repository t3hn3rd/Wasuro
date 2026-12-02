unit wasm.vm;

interface

uses
    wasm.types.builtin, wasm.vm.heap, wasm.vm.io,

    wasm.types.context,
    wasm.vm.opcodes, wasm.vm.opcodes.fc;

procedure init();
function tick(Context : PWASMProcessContext) : TWASMBoolean;

implementation

var
   OpcodeJumpTable : PWASMOpcodeJumpTable;

procedure _WASM_opcode_unimplemented(Context : PWASMProcessContext);
begin
     wasm.vm.io.writestringln('[wasm.vm] Unimplemented opcode used');
end;

procedure init();
begin
     {$IFDEF WASURO_DEBUG_OUTPUT}
     wasm.vm.io.writestringln('[wasm.vm] Init');
     {$ENDIF}
     OpcodeJumpTable := PWASMOpcodeJumpTable(wasm.vm.heap.alloc(sizeof(TWASMOpcodeJumpTable)));
     initializeOpcodeJumpTable(@OpcodeJumpTable^[0]);
     wasm.vm.opcodes.fc.init();
end;

function tick(Context : PWASMProcessContext) : TWASMBoolean;
begin
     if Context^.ExecutionState.Running then begin
        if Context^.ExecutionState.IP < Context^.ExecutionState.Limit then
           OpcodeJumpTable^[Context^.ExecutionState.Code[Context^.ExecutionState.IP]](Context)
        else
           Context^.ExecutionState.Running := false;
     end;
     tick:= Context^.ExecutionState.Running;
end;

end.


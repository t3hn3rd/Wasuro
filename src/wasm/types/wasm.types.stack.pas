unit wasm.types.stack;

interface

uses
    wasm.types.builtin, wasm.vm.heap, wasm.vm.io,
    wasm.types.enums, wasm.types.values;

const
    DEFAULT_STACK_SIZE = $100000;

function newStack(size : TWASMUInt32) : PWASMStack;
function newDefaultStack : PWASMStack;

procedure pushi32(stack : PWASMStack; value : TWASMInt32);
procedure pushi64(stack : PWASMStack; value : TWASMInt64);
procedure pushf32(stack : PWASMStack; value : TWASMFloat);
procedure pushf64(stack : PWASMStack; value : TWASMDouble);
procedure pushv128(stack : PWASMStack; value : uint128);
procedure pushfunc(stack : PWASMStack; value : TWASMUInt32);
procedure pushextn(stack : PWASMStack; value : TWASMUInt32);

function popi32(stack : PWASMStack) : TWASMInt32;
function popi64(stack : PWASMStack) : TWASMInt64;
function popf32(stack : PWASMStack) : TWASMFloat;
function popf64(stack : PWASMStack) : TWASMDouble;
function popv128(stack : PWASMStack) : uint128;
function popfunc(stack : PWASMStack) : TWASMUInt32;
function popextn(stack : PWASMStack) : TWASMUInt32;

procedure walk(stack : PWASMStack);

implementation

procedure safeIncrement(stack : PWASMStack); inline;
begin
    if(stack^.Top < stack^.Size) then begin
        inc(stack^.Top);
        if stack^.Top = stack^.Size then begin
            stack^.Full:= true;
        end;
    end else begin
        stack^.Full:= true;
    end;
end;

procedure safeDecrement(stack : PWASMStack); inline;
begin
    if(stack^.Top > 0) then begin
        dec(stack^.Top);
        stack^.Full:= false;
    end;
end;

function newStack(size: TWASMUInt32): PWASMStack;
begin
    newStack:= PWASMStack(wasm.vm.heap.alloc(sizeof(TWASMStack)));
    newStack^.Entries:= PWASMStackEntry(wasm.vm.heap.alloc(size * sizeof(TWASMStackEntry)));
    newStack^.Size:= size;
    newStack^.Top:= 0;
end;

function newDefaultStack: PWASMStack;
begin
    newDefaultStack:= newStack(DEFAULT_STACK_SIZE);
end;

procedure pushi32(stack: PWASMStack; value: TWASMInt32);
begin
    stack^.Entries[stack^.Top].ValueType:= vti32;
    stack^.Entries[stack^.Top].i32Value:= value;
    safeIncrement(stack);
end;

procedure pushi64(stack: PWASMStack; value: TWASMInt64);
begin
    stack^.Entries[stack^.Top].ValueType:= vti64;
    stack^.Entries[stack^.Top].i64Value:= value;
    safeIncrement(stack);
end;

procedure pushf32(stack: PWASMStack; value: TWASMFloat);
begin
    stack^.Entries[stack^.Top].ValueType:= vtf32;
    stack^.Entries[stack^.Top].f32Value:= value;
    safeIncrement(stack);
end;

procedure pushf64(stack: PWASMStack; value: TWASMDouble);
begin
    stack^.Entries[stack^.Top].ValueType:= vtf64;
    stack^.Entries[stack^.Top].f64Value:= value;
    safeIncrement(stack);
end;

procedure pushv128(stack: PWASMStack; value: uint128);
begin
    stack^.Entries[stack^.Top].ValueType:= vtv128;
    stack^.Entries[stack^.Top].v128Value:= value;
    safeIncrement(stack);
end;

procedure pushfunc(stack: PWASMStack; value: TWASMUInt32);
begin
    stack^.Entries[stack^.Top].ValueType:= vtfunc;
    stack^.Entries[stack^.Top].funcValue:= value;
    safeIncrement(stack);
end;

procedure pushextn(stack: PWASMStack; value: TWASMUInt32);
begin
    stack^.Entries[stack^.Top].ValueType:= vtextn;
    stack^.Entries[stack^.Top].extnValue:= value;
    safeIncrement(stack);
end;

function popi32(stack: PWASMStack): TWASMInt32;
begin
    safeDecrement(stack);
    popi32:= stack^.Entries[stack^.Top].i32Value;
end;

function popi64(stack: PWASMStack): TWASMInt64;
begin
    safeDecrement(stack);
    popi64:= stack^.Entries[stack^.Top].i64Value;
end;

function popf32(stack: PWASMStack): TWASMFloat;
begin
    safeDecrement(stack);
    popf32:= stack^.Entries[stack^.Top].f32Value;
end;

function popf64(stack: PWASMStack): TWASMDouble;
begin
    safeDecrement(stack);
    popf64:= stack^.Entries[stack^.Top].f64Value;
end;

function popv128(stack: PWASMStack): uint128;
begin
    safeDecrement(stack);
    popv128:= stack^.Entries[stack^.Top].v128Value;
end;

function popfunc(stack: PWASMStack): TWASMUInt32;
begin
    safeDecrement(stack);
    popfunc:= stack^.Entries[stack^.Top].funcValue;
end;

function popextn(stack: PWASMStack): TWASMUInt32;
begin
    safeDecrement(stack);
    popextn:= stack^.Entries[stack^.Top].extnValue;
end;

procedure walk(stack : PWASMStack);
{$IFDEF WASURO_DEBUG_OUTPUT}
var
    i : TWASMUInt32;
{$ENDIF}

begin
    {$IFDEF WASURO_DEBUG_OUTPUT}
    if stack^.Top = 0 then exit;
    for i:=stack^.Top-1 downto 0 do begin
        wasm.vm.io.writestring('[wasm.types.stack][-');
        wasm.vm.io.writeintWND(stack^.Top - i, 0);
        wasm.vm.io.writestring('] ');
        case stack^.Entries[i].ValueType of
            vti32:begin
                wasm.vm.io.writestring('i32: ');
                wasm.vm.io.writeintlnWND(stack^.Entries[i].i32Value, 0);
            end;
            vti64:begin
                wasm.vm.io.writestring('i64: ');
                wasm.vm.io.writeintlnWND(stack^.Entries[i].i64Value, 0);
            end;
            vtf32:begin
                wasm.vm.io.writestring('f32 bits: ');
                wasm.vm.io.writeintlnWND(TWASMUInt32(stack^.Entries[i].f32Value), 0);
            end;
            vtf64:begin
                wasm.vm.io.writestring('f64 bits (signed): ');
                wasm.vm.io.writeintlnWND(TWASMInt64(stack^.Entries[i].f64Value), 0);
            end;
            vtv128:begin
                wasm.vm.io.writestring('v128: ');
                wasm.vm.io.writeintWND(TWASMInt64(stack^.Entries[i].v128Value.low), 0);
                wasm.vm.io.writechar(' ');
                wasm.vm.io.writeintlnWND(TWASMInt64(stack^.Entries[i].v128Value.high), 0);
            end;
            vtfunc:begin
                wasm.vm.io.writestring('func: ');
                wasm.vm.io.writeintlnWND(stack^.Entries[i].funcValue, 0);
            end;
            vtextn:begin
                wasm.vm.io.writestring('extn: ');
                wasm.vm.io.writeintlnWND(stack^.Entries[i].extnValue, 0);
            end;
        end;
    end;
    {$ENDIF}
end;

end.

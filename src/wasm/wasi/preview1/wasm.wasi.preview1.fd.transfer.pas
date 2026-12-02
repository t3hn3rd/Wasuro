unit wasm.wasi.preview1.fd.transfer;

interface

uses
    wasm.types.builtin,
    wasm.types.context;

procedure fd_transfer(ctx : PWASMProcessContext; reading : TWASMBoolean);

implementation

uses
    wasm.types.heap,
    wasm.types.stack,
    wasm.types.values,
    wasm.types.wasi,
    wasm.vm.heap;

function decode_u32(bytes : TWASMPUInt8) : TWASMUInt32;
begin
    decode_u32 := TWASMUInt32(bytes[0]) or (TWASMUInt32(bytes[1]) shl 8) or
        (TWASMUInt32(bytes[2]) shl 16) or (TWASMUInt32(bytes[3]) shl 24);
end;

function prepare_vectors(mem : PWasmHeap; offset, count : TWASMUInt32; vectors : PWASIIoVec; var bounceSize : TWASMUInt32) : TWASMUInt32;
var
    i     : TWASMUInt32;
    bytes : array[0..7] of TWASMUInt8;
    total : TWASMUInt64;
begin
    bounceSize := 0;
    total := 0;
    if count = 0 then exit(WASI_ESUCCESS);
    for i := 0 to count - 1 do begin
        if not read_span(mem, offset + i * 8, 8, @bytes[0]) then exit(WASI_EFAULT);
        vectors[i].BufPtr := decode_u32(@bytes[0]);
        vectors[i].BufLen := decode_u32(@bytes[4]);
        if vectors[i].BufLen = 0 then continue;
        if not valid_span(mem, vectors[i].BufPtr, vectors[i].BufLen) then exit(WASI_EFAULT);
        total := total + vectors[i].BufLen;
        if total > High(TWASMUInt32) then exit(WASI_EOVERFLOW);
        if (vectors[i].BufLen > PAGE_SIZE - (vectors[i].BufPtr mod PAGE_SIZE)) and
           (vectors[i].BufLen > bounceSize) then
            bounceSize := vectors[i].BufLen;
    end;
    prepare_vectors := WASI_ESUCCESS;
end;

function transfer_vectors(ctx : PWASMProcessContext; fd, count : TWASMUInt32; vectors : PWASIIoVec; bounce : TWASMPUInt8; reading : TWASMBoolean; var total : TWASMUInt32) : TWASMUInt32;
var
    mem      : PWasmHeap;
    i        : TWASMUInt32;
    offset   : TWASMUInt32;
    size     : TWASMUInt32;
    done     : TWASMUInt32;
    data     : TWASMPUInt8;
    buffered : TWASMBoolean;
begin
    total := 0;
    if count = 0 then exit(WASI_ESUCCESS);
    mem := ctx^.ExecutionState.Memory;
    for i := 0 to count - 1 do begin
        offset := vectors[i].BufPtr;
        size := vectors[i].BufLen;
        if size = 0 then continue;
        buffered := size > PAGE_SIZE - (offset mod PAGE_SIZE);
        if buffered then
            data := bounce
        else
            data := get_ptr(offset, mem);
        if reading then
            done := ctx^.WASIHooks.OnFdRead(fd, data, size)
        else begin
            if buffered then read_span(mem, offset, size, data);
            done := ctx^.WASIHooks.OnFdWrite(fd, data, size);
        end;
        if done > size then exit(WASI_EIO);
        if reading and buffered then write_span(mem, offset, done, data);
        inc(total, done);
        if done < size then break;
    end;
    transfer_vectors := WASI_ESUCCESS;
end;

function run_transfer(ctx : PWASMProcessContext; fd, iovs, count, resultPtr : TWASMUInt32; reading : TWASMBoolean) : TWASMUInt32;
var
    mem        : PWasmHeap;
    vectors    : PWASIIoVec;
    vectorSize : TWASMUInt64;
    bounce     : TWASMPUInt8;
    bounceSize : TWASMUInt32;
    total      : TWASMUInt32;
    status     : TWASMUInt32;
    bytes      : array[0..3] of TWASMUInt8;
begin
    if reading then begin
        if ctx^.WASIHooks.OnFdRead = nil then exit(WASI_ENOSYS);
    end else if ctx^.WASIHooks.OnFdWrite = nil then
        exit(WASI_ENOSYS);
    mem := ctx^.ExecutionState.Memory;
    if not valid_span(mem, resultPtr, 4) then exit(WASI_EFAULT);
    vectorSize := TWASMUInt64(count) * 8;
    if vectorSize > High(TWASMUInt32) then exit(WASI_EOVERFLOW);
    vectors := nil;
    if count <> 0 then begin
        if not valid_span(mem, iovs, vectorSize) then exit(WASI_EFAULT);
        vectors := PWASIIoVec(wasm.vm.heap.alloc(TWASMUInt32(vectorSize)));
        if vectors = nil then exit(WASI_ENOMEM);
    end;
    status := prepare_vectors(mem, iovs, count, vectors, bounceSize);
    bounce := nil;
    if (status = WASI_ESUCCESS) and (bounceSize <> 0) then begin
        bounce := TWASMPUInt8(wasm.vm.heap.alloc(bounceSize));
        if bounce = nil then status := WASI_ENOMEM;
    end;
    if status = WASI_ESUCCESS then
        status := transfer_vectors(ctx, fd, count, vectors, bounce, reading, total);
    if bounce <> nil then wasm.vm.heap.free(TWASMVoid(bounce));
    if vectors <> nil then wasm.vm.heap.free(TWASMVoid(vectors));
    if status = WASI_ESUCCESS then begin
        bytes[0] := TWASMUInt8(total and $FF);
        bytes[1] := TWASMUInt8((total shr 8) and $FF);
        bytes[2] := TWASMUInt8((total shr 16) and $FF);
        bytes[3] := TWASMUInt8(total shr 24);
        write_span(mem, resultPtr, 4, @bytes[0]);
    end;
    run_transfer := status;
end;

procedure fd_transfer(ctx : PWASMProcessContext; reading : TWASMBoolean);
var
    os        : PWASMStack;
    fd        : TWASMUInt32;
    iovs      : TWASMUInt32;
    count     : TWASMUInt32;
    resultPtr : TWASMUInt32;
begin
    os := ctx^.ExecutionState.Operand_Stack;
    resultPtr := TWASMUInt32(wasm.types.stack.popi32(os));
    count := TWASMUInt32(wasm.types.stack.popi32(os));
    iovs := TWASMUInt32(wasm.types.stack.popi32(os));
    fd := TWASMUInt32(wasm.types.stack.popi32(os));
    wasm.types.stack.pushi32(os, TWASMInt32(run_transfer(ctx, fd, iovs, count, resultPtr, reading)));
end;

end.

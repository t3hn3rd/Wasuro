program WASURO;

uses
    sysutils,
    wasm.vm.io,
    wasm.vm.heap,
    wasm.types.builtin,
    wasm.types.context,
    wasm,

    lmemorymanager,

    { Emu-layer OS hooks }
    wasi.emu.hooks

    { External heap management }

    {$IFDEF WASURO_RUN_TESTS}
    , wasm.test
    , wasm.test.framework
    {$ENDIF}
    ;

{ Send VM diagnostics to stderr, separate from guest stdout. }
procedure emu_writechar(ch : TWASMChar);
begin
    Write(StdErr, ch);
end;

{ Fake copy }
procedure emu_copy(source, destination : TWASMVoid; size : TWASMUInt32);
begin
    if size = 0 then exit;
    Move(source^, destination^, size);
end;

var
   Context : PWASMProcessContext;
   ModuleSize     : Int64;
   ModuleBuffer   : TWASMPUInt8;
   ModuleFile     : File;
   ExitStatus     : TWASMUInt32;

begin
    wasm.vm.heap.register(@kalloc, @emu_copy, @kfree);

    { Wire up the IO subsystem before anything else }
    wasm.vm.io.io_set_writechar(@emu_writechar);

    {$IFDEF WASURO_RUN_TESTS}
    wasm.wasm_init;
    wasm.test.run_all_tests;
    halt(wasm.test.framework.FailedTests);
    {$ELSE}
    {$IFDEF WASURO_DEBUG_OUTPUT}
    wasm.vm.io.writestringln('WASURO - WebAssembly Runtime in Object Pascal');
    {$ENDIF}
    wasm.wasm_init;

    if ParamCount > 0 then begin
        if not FileExists(ParamStr(1)) then begin
            wasm.vm.io.writestringln('File not found.');
            halt(1);
        end;
        Assign(ModuleFile, ParamStr(1));
        Reset(ModuleFile, 1);
        ModuleSize := FileSize(ModuleFile);
        GetMem(ModuleBuffer, ModuleSize);
        BlockRead(ModuleFile, ModuleBuffer^, ModuleSize);
        Close(ModuleFile);
        {$IFDEF WASURO_DEBUG_OUTPUT}
            write(StdErr, 'Module loaded from file: ');
            writeln(StdErr, ParamStr(1));
        {$ENDIF}

        { Load, configure, and run the WASM module }
        Context := wasm.wasm_load(ModuleBuffer, TWASMPUInt8(ModuleBuffer + ModuleSize));

        if (Context = nil) or (not Context^.ValidBinary) then begin
            wasm.vm.io.writestringln('Error: Invalid WASM binary.');
            wasm.wasm_destroy(Context);
            FreeMem(ModuleBuffer);
            halt(1);
        end;

        { Register emu-layer OS hooks and WASI preview1 into context }
        wasi.emu.hooks.register_emu_hooks(Context);
        wasm.wasm_register_wasi_preview1(Context);

        { Find _start and run to completion }
        if not wasm.wasm_start(Context) then begin
            wasm.vm.io.writestringln('No _start export found.');
            wasm.wasm_destroy(Context);
            FreeMem(ModuleBuffer);
            halt(1);
        end;

        {$IFDEF WASURO_DEBUG_OUTPUT}
        wasm.wasm_dump_state(Context);
        {$ENDIF}

        ExitStatus := Context^.ExitCode;
        wasm.wasm_destroy(Context);
        FreeMem(ModuleBuffer);
        halt(ExitStatus);
    end else begin
        wasm.vm.io.writestringln('Usage: WASURO <module.wasm>');
        halt(1);
    end;
    {$ENDIF}
end.


unit wasm.wasi.preview1.fd.write;

interface

uses
    wasm.types.context;

procedure _WASI_fd_write(Context : PWASMProcessContext);

implementation

uses
    wasm.wasi.preview1.fd.transfer;

procedure _WASI_fd_write(Context : PWASMProcessContext);
begin
    fd_transfer(Context, false);
end;

end.

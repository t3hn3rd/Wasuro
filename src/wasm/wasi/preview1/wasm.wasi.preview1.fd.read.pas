unit wasm.wasi.preview1.fd.read;

interface

uses
    wasm.types.context;

procedure _WASI_fd_read(Context : PWASMProcessContext);

implementation

uses
    wasm.wasi.preview1.fd.transfer;

procedure _WASI_fd_read(Context : PWASMProcessContext);
begin
    fd_transfer(Context, true);
end;

end.

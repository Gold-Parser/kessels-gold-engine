{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Input text: an immutable UTF-16 code unit buffer with zero-copy slices. }
unit Gold.Engine.Text;

{$I Gold.Defines.inc}

interface

uses
{$IFDEF FPC}
  SysUtils, Classes,
{$ELSE}
  System.SysUtils, System.Classes,
{$ENDIF}
  Gold.Engine.Types;

type
  { Slices handed out by Slice() point into this object: keep it alive while
    tokens that were produced from it are in use. }
  TUtf16Text = class
  private
    FText: UnicodeString; { never modified after construction }
    FData: PWideChar;
  public
    constructor Create(const AText: UnicodeString);
    class function FromString(const AText: UnicodeString): TUtf16Text; static;
    { Decodes bytes. BOM sniffing: EF BB BF = UTF-8, FF FE = UTF-16LE, FE FF = UTF-16BE; none = UTF-8. }
    class function FromBytes(const ABytes: TBytes): TUtf16Text; static;
    class function FromFile(const APath: string): TUtf16Text; static;
    function At(AIndex: Integer): WideChar; inline;
    function Slice(AStart, ACount: Integer): TTextSlice;
    function Count: Integer; inline;
    property Data: PWideChar read FData;
  end;

implementation

constructor TUtf16Text.Create(const AText: UnicodeString);
begin
  inherited Create;
  FText := AText;
  FData := PWideChar(FText);
end;

class function TUtf16Text.FromString(const AText: UnicodeString): TUtf16Text;
begin
  Result := TUtf16Text.Create(AText);
end;

class function TUtf16Text.FromBytes(const ABytes: TBytes): TUtf16Text;
var
  Encoding: TEncoding;
  Skip, Size: Integer;
{$IFDEF FPC}
  Raw: RawByteString;
{$ENDIF}
begin
  Size := System.Length(ABytes);
  Skip := 0;
  Encoding := TEncoding.UTF8;
  if (Size >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
    Skip := 3
  else if (Size >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
  begin
    Encoding := TEncoding.Unicode;
    Skip := 2;
  end
  else if (Size >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
  begin
    Encoding := TEncoding.BigEndianUnicode;
    Skip := 2;
  end;
  if Size - Skip <= 0 then
    Result := TUtf16Text.Create('')
{$IFDEF FPC}
  else if Encoding = TEncoding.UTF8 then
  begin
    { Free Pascal's TEncoding.UTF8 converts through the system code page; decode explicitly. }
    SetString(Raw, PAnsiChar(@ABytes[Skip]), Size - Skip);
    SetCodePage(Raw, CP_UTF8, False);
    Result := TUtf16Text.Create(UTF8Decode(Raw));
  end
{$ENDIF}
  else
    Result := TUtf16Text.Create(Encoding.GetString(ABytes, Skip, Size - Skip));
end;

class function TUtf16Text.FromFile(const APath: string): TUtf16Text;
var
  Stream: TFileStream;
  Bytes: TBytes;
begin
  Stream := TFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Bytes, Stream.Size);
    if System.Length(Bytes) > 0 then
      Stream.ReadBuffer(Bytes[0], System.Length(Bytes));
  finally
    Stream.Free;
  end;
  Result := FromBytes(Bytes);
end;

function TUtf16Text.At(AIndex: Integer): WideChar;
begin
  Result := FData[AIndex];
end;

function TUtf16Text.Count: Integer;
begin
  Result := System.Length(FText);
end;

function TUtf16Text.Slice(AStart, ACount: Integer): TTextSlice;
begin
  Result := TTextSlice.Make(@FData[AStart], ACount);
end;

end.

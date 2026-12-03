unit luni_gpu_gl;

{$mode objfpc}{$H+}

{ OpenGL 3.3 Core instanced uber-quad GPU renderer for Luni.
  Consumes the exact 128-byte TLuniInstance stream (luni_render_types), R8 glyph
  atlas (luni_text), and RGBA8 image atlas (luni_image), matching shader.wgsl semantics.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Classes, Math,
  gl, glext,
  luni_render_types, luni_staging, luni_image, luni_text;

type
  TLuniGlUberRenderer = class
  private
    FInitialized: Boolean;
    FProgram: GLuint;
    FVao: GLuint;
    FVbo: GLuint;
    FVboCap: LongWord;
    FTextTex: GLuint;
    FImageTex: GLuint;
    FLocViewport: GLint;
    FLocTextAtlas: GLint;
    FLocImageAtlas: GLint;
    FLocTextAtlasSize: GLint;
    FLocImageAtlasSize: GLint;
    FLastGlyphCount: Integer;
    FLastError: string;
    function CompileShader(ShaderType: GLenum; const Src: AnsiString): GLuint;
  public
    constructor Create;
    destructor Destroy; override;
    function InitGL: Boolean;
    procedure RenderFrame(ViewportW, ViewportH: Integer; const Instances: TLuniInstanceArray;
      TextSys: TLuniTextSystem; ImgAtlas: TLuniImageAtlas; ClearR, ClearG, ClearB, ClearA: Single);
    property Initialized: Boolean read FInitialized;
    property LastError: string read FLastError;
    property VboCapacity: LongWord read FVboCap;
  end;

function UberVertexShaderSrc: AnsiString;
function UberFragmentShaderSrc: AnsiString;

implementation

const
  GL_R8_FMT = $8229;
  GL_RED_COMP = $1903;

function UberVertexShaderSrc: AnsiString;
begin
  Result :=
    '#version 330 core' + #10 +
    'layout(location = 0) in vec4 a_rect;' + #10 +
    'layout(location = 1) in vec4 a_radii;' + #10 +
    'layout(location = 2) in vec4 a_fill;' + #10 +
    'layout(location = 3) in vec4 a_border;' + #10 +
    'layout(location = 4) in vec4 a_params;' + #10 +
    'layout(location = 5) in vec4 a_uv;' + #10 +
    'layout(location = 6) in vec4 a_clip;' + #10 +
    'layout(location = 7) in uvec4 a_fade;' + #10 +
    'uniform vec2 u_viewport;' + #10 +
    'out vec2 v_p;' + #10 +
    'flat out vec4 v_rect;' + #10 +
    'flat out vec4 v_radii;' + #10 +
    'flat out vec4 v_fill;' + #10 +
    'flat out vec4 v_border;' + #10 +
    'flat out vec4 v_params;' + #10 +
    'flat out vec4 v_uv;' + #10 +
    'flat out vec4 v_clip;' + #10 +
    'flat out uvec4 v_fade;' + #10 +
    'void main() {' + #10 +
    '  vec2 corner = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1));' + #10 +
    '  float kind = a_params.y;' + #10 +
    '  float grow = 1.0 + a_params.z * 2.0;' + #10 +
    '  if (kind > 0.5 && kind < 1.5) grow = a_params.z * 3.0 + 1.0;' + #10 +
    '  else if (kind > 1.5 && kind < 2.5) grow = 0.0;' + #10 +
    '  else if (kind > 6.5 && kind < 7.5) grow = 1.0;' + #10 +
    '  vec2 lo = a_rect.xy - vec2(grow);' + #10 +
    '  vec2 hi = lo + a_rect.zw + vec2(2.0 * grow);' + #10 +
    '  vec2 p = mix(lo, hi, corner);' + #10 +
    '  vec2 ndc = vec2(p.x / max(u_viewport.x, 1.0) * 2.0 - 1.0, 1.0 - p.y / max(u_viewport.y, 1.0) * 2.0);' + #10 +
    '  gl_Position = vec4(ndc, 0.0, 1.0);' + #10 +
    '  v_p = p;' + #10 +
    '  v_rect = a_rect;' + #10 +
    '  v_radii = a_radii;' + #10 +
    '  v_fill = a_fill;' + #10 +
    '  v_border = a_border;' + #10 +
    '  v_params = a_params;' + #10 +
    '  v_uv = a_uv;' + #10 +
    '  v_clip = a_clip;' + #10 +
    '  v_fade = a_fade;' + #10 +
    '}' + #10;
end;

function UberFragmentShaderSrc: AnsiString;
begin
  Result :=
    '#version 330 core' + #10 +
    'uniform sampler2D u_text_atlas;' + #10 +
    'uniform sampler2D u_image_atlas;' + #10 +
    'uniform float u_text_atlas_size;' + #10 +
    'uniform float u_image_atlas_size;' + #10 +
    'in vec2 v_p;' + #10 +
    'flat in vec4 v_rect;' + #10 +
    'flat in vec4 v_radii;' + #10 +
    'flat in vec4 v_fill;' + #10 +
    'flat in vec4 v_border;' + #10 +
    'flat in vec4 v_params;' + #10 +
    'flat in vec4 v_uv;' + #10 +
    'flat in vec4 v_clip;' + #10 +
    'flat in uvec4 v_fade;' + #10 +
    'out vec4 frag_color;' + #10 +
    'vec3 srgb_encode(vec3 x) {' + #10 +
    '  vec3 v = clamp(x, vec3(0.0), vec3(1.0));' + #10 +
    '  vec3 lo = v * 12.92;' + #10 +
    '  vec3 hi = 1.055 * pow(v, vec3(1.0 / 2.4)) - 0.055;' + #10 +
    '  return mix(hi, lo, lessThanEqual(v, vec3(0.0031308)));' + #10 +
    '}' + #10 +
    'float rounded_sdf(vec2 p, vec2 half_sz, float r) {' + #10 +
    '  vec2 q = abs(p) - half_sz + vec2(r);' + #10 +
    '  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;' + #10 +
    '}' + #10 +
    'float gaussian1d(float x, float sigma) {' + #10 +
    '  return exp(-(x * x) / (2.0 * sigma * sigma)) / (sqrt(2.0 * 3.14159265) * sigma);' + #10 +
    '}' + #10 +
    'float erf_approx(float x) {' + #10 +
    '  float s = sign(x); float a = abs(x);' + #10 +
    '  float r = 1.0 + (0.278393 + (0.230389 + 0.078108 * (a * a)) * a) * a;' + #10 +
    '  r = r * r; return s - s / (r * r);' + #10 +
    '}' + #10 +
    'float shadow_x(float x, float y, float sigma, float rad, vec2 half_sz) {' + #10 +
    '  float delta = min(half_sz.y - rad - abs(y), 0.0);' + #10 +
    '  float curved = half_sz.x - rad + sqrt(max(0.0, rad * rad - delta * delta));' + #10 +
    '  float k = sqrt(0.5) / sigma;' + #10 +
    '  return (0.5 + 0.5 * erf_approx((x + curved) * k)) - (0.5 + 0.5 * erf_approx((x - curved) * k));' + #10 +
    '}' + #10 +
    'float shadow_box(vec2 p, vec2 half_sz, float sigma, float rad) {' + #10 +
    '  if (abs(p.x) <= half_sz.x - 6.0 * sigma && abs(p.y) <= half_sz.y - rad - 6.0 * sigma) return 0.99863125;' + #10 +
    '  float start_y = clamp(-3.0 * sigma, p.y - half_sz.y, p.y + half_sz.y);' + #10 +
    '  float end_y = clamp(3.0 * sigma, p.y - half_sz.y, p.y + half_sz.y);' + #10 +
    '  float step_y = (end_y - start_y) / 4.0;' + #10 +
    '  float y = start_y + step_y * 0.5; float v = 0.0;' + #10 +
    '  for (int i = 0; i < 4; i++) {' + #10 +
    '    v += shadow_x(p.x, p.y - y, sigma, rad, half_sz) * gaussian1d(y, sigma) * step_y;' + #10 +
    '    y += step_y;' + #10 +
    '  }' + #10 +
    '  return v;' + #10 +
    '}' + #10 +
    'void main() {' + #10 +
    '  if (v_p.x < v_clip.x || v_p.y < v_clip.y || v_p.x > v_clip.z || v_p.y > v_clip.w) discard;' + #10 +
    '  float kind = v_params.y;' + #10 +
    '  vec2 half_sz = v_rect.zw * 0.5;' + #10 +
    '  vec2 center = v_rect.xy + half_sz;' + #10 +
    '  float rad = min(v_radii.x, min(half_sz.x, half_sz.y));' + #10 +
    '  if (kind > 0.5 && kind < 1.5) {' + #10 +
    '    float sigma = max(v_params.z, 0.5);' + #10 +
    '    float sc = shadow_box(v_p - center, half_sz, sigma, rad);' + #10 +
    '    vec4 sc_col = v_fill * sc;' + #10 +
    '    if (sc_col.a <= 0.0001) discard;' + #10 +
    '    vec3 lin = sc_col.rgb / sc_col.a;' + #10 +
    '    frag_color = vec4(srgb_encode(lin) * sc_col.a, sc_col.a);' + #10 +
    '    return;' + #10 +
    '  }' + #10 +
    '  if (kind > 1.5 && kind < 2.5) {' + #10 +
    '    if (v_params.z >= 0.5) {' + #10 +
    '      vec2 local_uv = clamp((v_p - v_rect.xy) / max(v_rect.zw, vec2(1.0)), vec2(0.0), vec2(1.0));' + #10 +
    '      vec2 atlas_uv = (v_uv.xy + local_uv * v_uv.zw) / u_text_atlas_size;' + #10 +
    '      float cov = texture(u_text_atlas, atlas_uv).r;' + #10 +
    '      if (cov <= 0.002) discard;' + #10 +
    '      float a = v_fill.a * cov;' + #10 +
    '      vec3 lin = (v_fill.a > 0.0001) ? (v_fill.rgb / v_fill.a) : vec3(0.0);' + #10 +
    '      frag_color = vec4(srgb_encode(lin) * a, a);' + #10 +
    '    } else {' + #10 +
    '      discard;' + #10 +
    '    }' + #10 +
    '    return;' + #10 +
    '  }' + #10 +
    '  if (kind > 6.5 && kind < 7.5) {' + #10 +
    '    float d = rounded_sdf(v_p - center, half_sz, rad);' + #10 +
    '    float cov = 1.0 - smoothstep(-0.5, 0.5, d);' + #10 +
    '    if (cov <= 0.001) discard;' + #10 +
    '    vec2 local_uv = clamp((v_p - v_rect.xy) / max(v_rect.zw, vec2(1.0)), vec2(0.0), vec2(1.0));' + #10 +
    '    vec2 atlas_uv = (v_uv.xy + local_uv * v_uv.zw) / u_image_atlas_size;' + #10 +
    '    vec4 tex = texture(u_image_atlas, atlas_uv);' + #10 +
    '    float a = tex.a * v_fill.a * cov;' + #10 +
    '    frag_color = vec4(tex.rgb * a, a);' + #10 +
    '    return;' + #10 +
    '  }' + #10 +
    '  float d = rounded_sdf(v_p - center, half_sz, rad);' + #10 +
    '  float cov = 1.0 - smoothstep(-0.5, 0.5, d);' + #10 +
    '  if (cov <= 0.001) discard;' + #10 +
    '  vec4 base_fill = v_fill;' + #10 +
    '  if (kind > 3.5 && kind < 4.5) {' + #10 +
    '    float t = clamp((v_p.y - v_rect.y) / max(v_rect.w, 1.0), 0.0, 1.0);' + #10 +
    '    base_fill = mix(v_fill, v_uv, t);' + #10 +
    '  }' + #10 +
    '  float bw = v_params.x;' + #10 +
    '  vec4 out_col = base_fill * cov;' + #10 +
    '  if (bw > 0.0 && v_border.a > 0.0) {' + #10 +
    '    float bcov = smoothstep(-bw - 0.5, -bw + 0.5, d) * cov;' + #10 +
    '    float fcov = cov - bcov;' + #10 +
    '    out_col = base_fill * fcov + v_border * bcov;' + #10 +
    '  }' + #10 +
    '  if (out_col.a <= 0.0001) discard;' + #10 +
    '  vec3 lin_rgb = out_col.rgb / out_col.a;' + #10 +
    '  frag_color = vec4(srgb_encode(lin_rgb) * out_col.a, out_col.a);' + #10 +
    '}' + #10;
end;

constructor TLuniGlUberRenderer.Create;
begin
  inherited Create;
  FInitialized := False;
  FVboCap := 0;
  FLastGlyphCount := -1;
end;

destructor TLuniGlUberRenderer.Destroy;
begin
  if FInitialized then
  begin
    if FTextTex <> 0 then glDeleteTextures(1, @FTextTex);
    if FImageTex <> 0 then glDeleteTextures(1, @FImageTex);
    if FVbo <> 0 then glDeleteBuffers(1, @FVbo);
    if FVao <> 0 then glDeleteVertexArrays(1, @FVao);
    if FProgram <> 0 then glDeleteProgram(FProgram);
  end;
  inherited Destroy;
end;

function TLuniGlUberRenderer.CompileShader(ShaderType: GLenum; const Src: AnsiString): GLuint;
var
  Sh: GLuint;
  P: PAnsiChar;
  Status, LogLen: GLint;
  LogBuf: AnsiString;
begin
  Sh := glCreateShader(ShaderType);
  P := PAnsiChar(Src);
  glShaderSource(Sh, 1, @P, nil);
  glCompileShader(Sh);
  glGetShaderiv(Sh, GL_COMPILE_STATUS, @Status);
  if Status = 0 then
  begin
    LogLen := 0;
    glGetShaderiv(Sh, GL_INFO_LOG_LENGTH, @LogLen);
    if LogLen > 1 then
    begin
      SetLength(LogBuf, LogLen);
      glGetShaderInfoLog(Sh, LogLen, nil, PAnsiChar(LogBuf));
      FLastError := 'Shader compile failed: ' + LogBuf;
    end
    else
      FLastError := 'Shader compile failed';
    glDeleteShader(Sh);
    Exit(0);
  end;
  Result := Sh;
end;

function TLuniGlUberRenderer.InitGL: Boolean;
var
  VS, FS: GLuint;
  Status: GLint;
  Stride, Off: Integer;
begin
  if FInitialized then Exit(True);
  if not Load_GL_VERSION_3_3() then
  begin
    FLastError := 'OpenGL 3.3 Core functions unavailable';
    Exit(False);
  end;

  VS := CompileShader(GL_VERTEX_SHADER, UberVertexShaderSrc);
  if VS = 0 then Exit(False);
  FS := CompileShader(GL_FRAGMENT_SHADER, UberFragmentShaderSrc);
  if FS = 0 then
  begin
    glDeleteShader(VS);
    Exit(False);
  end;

  FProgram := glCreateProgram();
  glAttachShader(FProgram, VS);
  glAttachShader(FProgram, FS);
  glLinkProgram(FProgram);
  glDeleteShader(VS);
  glDeleteShader(FS);

  glGetProgramiv(FProgram, GL_LINK_STATUS, @Status);
  if Status = 0 then
  begin
    FLastError := 'Program link failed';
    Exit(False);
  end;

  FLocViewport := glGetUniformLocation(FProgram, 'u_viewport');
  FLocTextAtlas := glGetUniformLocation(FProgram, 'u_text_atlas');
  FLocImageAtlas := glGetUniformLocation(FProgram, 'u_image_atlas');
  FLocTextAtlasSize := glGetUniformLocation(FProgram, 'u_text_atlas_size');
  FLocImageAtlasSize := glGetUniformLocation(FProgram, 'u_image_atlas_size');

  glGenVertexArrays(1, @FVao);
  glBindVertexArray(FVao);

  glGenBuffers(1, @FVbo);
  glBindBuffer(GL_ARRAY_BUFFER, FVbo);
  FVboCap := 64;
  glBufferData(GL_ARRAY_BUFFER, FVboCap * SizeOf(TLuniInstance), nil, GL_STREAM_DRAW);

  Stride := SizeOf(TLuniInstance);
  for Off := 0 to 6 do
  begin
    glEnableVertexAttribArray(Off);
    glVertexAttribPointer(Off, 4, GL_FLOAT, GL_FALSE, Stride, Pointer(PtrUInt(Off * 16)));
    glVertexAttribDivisor(Off, 1);
  end;
  glEnableVertexAttribArray(7);
  glVertexAttribIPointer(7, 4, GL_UNSIGNED_INT, Stride, Pointer(PtrUInt(7 * 16)));
  glVertexAttribDivisor(7, 1);

  { Text R8 atlas texture }
  glGenTextures(1, @FTextTex);
  glBindTexture(GL_TEXTURE_2D, FTextTex);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_R8_FMT, GLYPH_ATLAS_SIZE, GLYPH_ATLAS_SIZE, 0, GL_RED_COMP, GL_UNSIGNED_BYTE, nil);

  { Image RGBA8 atlas texture }
  glGenTextures(1, @FImageTex);
  glBindTexture(GL_TEXTURE_2D, FImageTex);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, IMAGE_ATLAS_SIZE, IMAGE_ATLAS_SIZE, 0, GL_RGBA, GL_UNSIGNED_BYTE, nil);

  FInitialized := True;
  Result := True;
end;

procedure TLuniGlUberRenderer.RenderFrame(ViewportW, ViewportH: Integer; const Instances: TLuniInstanceArray;
  TextSys: TLuniTextSystem; ImgAtlas: TLuniImageAtlas; ClearR, ClearG, ClearB, ClearA: Single);
var
  Count, NewCap: LongWord;
begin
  if not FInitialized then Exit;

  glViewport(0, 0, ViewportW, ViewportH);
  glClearColor(ClearR, ClearG, ClearB, ClearA);
  glClear(GL_COLOR_BUFFER_BIT);

  Count := Length(Instances);
  if Count = 0 then Exit;

  glEnable(GL_BLEND);
  glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);

  glUseProgram(FProgram);
  glUniform2f(FLocViewport, ViewportW, ViewportH);
  glUniform1i(FLocTextAtlas, 0);
  glUniform1i(FLocImageAtlas, 1);
  glUniform1f(FLocTextAtlasSize, GLYPH_ATLAS_SIZE);
  glUniform1f(FLocImageAtlasSize, IMAGE_ATLAS_SIZE);

  if (TextSys <> nil) and TextSys.FreeTypeReady and (TextSys.GlyphCount <> FLastGlyphCount) then
  begin
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, FTextTex);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, GLYPH_ATLAS_SIZE, GLYPH_ATLAS_SIZE,
      GL_RED_COMP, GL_UNSIGNED_BYTE, @TextSys.AtlasR8[0]);
    FLastGlyphCount := TextSys.GlyphCount;
  end;

  if (ImgAtlas <> nil) and ImgAtlas.Dirty then
  begin
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, FImageTex);
    glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, IMAGE_ATLAS_SIZE, IMAGE_ATLAS_SIZE,
      GL_RGBA, GL_UNSIGNED_BYTE, @ImgAtlas.PagePixels[0]);
    ImgAtlas.Dirty := False;
  end;

  glBindVertexArray(FVao);
  glBindBuffer(GL_ARRAY_BUFFER, FVbo);
  if Count > FVboCap then
  begin
    NewCap := NextCapPow2(FVboCap, Count);
    FVboCap := NewCap;
    glBufferData(GL_ARRAY_BUFFER, FVboCap * SizeOf(TLuniInstance), nil, GL_STREAM_DRAW);
  end;
  glBufferSubData(GL_ARRAY_BUFFER, 0, Count * SizeOf(TLuniInstance), @Instances[0]);

  glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, Count);
end;

end.

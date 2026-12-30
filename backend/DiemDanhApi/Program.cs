using System.Text.Json;
using DiemDanhApi.Data;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// Lắng nghe HTTP thuần trên mọi IP LAN (0.0.0.0:5000) + IPv6 localhost ([::1]:5000) để cả Android/LAN và trình duyệt Windows mở http://localhost:5000/swagger tức thì
builder.WebHost.UseUrls("http://0.0.0.0:5000", "http://[::1]:5000");

builder.Services.AddControllers()
    .AddJsonOptions(options =>
    {
        options.JsonSerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.CamelCase;
        options.JsonSerializerOptions.PropertyNameCaseInsensitive = true;
    });

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseSqlServer(builder.Configuration.GetConnectionString("DefaultConnection")));

builder.Services.AddCors(options =>
{
    options.AddDefaultPolicy(policy =>
        policy.AllowAnyOrigin()
              .AllowAnyHeader()
              .AllowAnyMethod());
});

var app = builder.Build();

// Tự động khởi tạo DB DiemDanhDb và seed 4 tài khoản mẫu + cấu hình lương
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    AppDbContext.InitializeAndSeed(db);
}

// Luôn bật Swagger UI ở /swagger để demo và test API
app.UseSwagger();
app.UseSwaggerUI();

app.UseCors();

// Không dùng UseHttpsRedirection() để tránh lỗi SSL self-signed trên Android
app.MapControllers();

app.Run();

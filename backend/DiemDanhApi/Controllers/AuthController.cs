using DiemDanhApi.Data;
using DiemDanhApi.Models;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace DiemDanhApi.Controllers;

[ApiController]
[Route("api/auth")]
public class AuthController : ControllerBase
{
    private readonly AppDbContext _db;

    public AuthController(AppDbContext db)
    {
        _db = db;
    }

    [HttpPost("login")]
    public async Task<ActionResult<LoginResponse>> Login([FromBody] LoginRequest request)
    {
        var normalized = (request.Username ?? string.Empty).Trim().ToLowerInvariant();
        if (string.IsNullOrEmpty(normalized) || string.IsNullOrEmpty(request.Password))
        {
            return Ok(new LoginResponse(null, "Sai tên đăng nhập hoặc mật khẩu!"));
        }

        var user = await _db.Users
            .AsNoTracking()
            .FirstOrDefaultAsync(u => u.Username.ToLower() == normalized);

        if (user == null || user.Password != request.Password)
        {
            return Ok(new LoginResponse(null, "Sai tên đăng nhập hoặc mật khẩu!"));
        }

        if (user.IsDeleted)
        {
            return Ok(new LoginResponse(null, "Tài khoản này đã bị Admin xóa khỏi hệ thống."));
        }

        if (user.IsLocked)
        {
            var reasonText = string.IsNullOrWhiteSpace(user.LockReason)
                ? string.Empty
                : $" Lý do: {user.LockReason.Trim()}";
            return Ok(new LoginResponse(null, $"Tài khoản đang bị khóa!{reasonText}"));
        }

        return Ok(new LoginResponse(UserDto.FromEntity(user), null));
    }
}

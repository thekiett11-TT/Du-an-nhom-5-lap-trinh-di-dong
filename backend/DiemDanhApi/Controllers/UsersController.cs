using DiemDanhApi.Data;
using DiemDanhApi.Models;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace DiemDanhApi.Controllers;

[ApiController]
[Route("api/users")]
public class UsersController : ControllerBase
{
    private readonly AppDbContext _db;

    public UsersController(AppDbContext db)
    {
        _db = db;
    }

    [HttpGet]
    public async Task<ActionResult<List<UserDto>>> GetUsers([FromQuery] bool includeDeleted = false)
    {
        var query = _db.Users.AsNoTracking();
        if (!includeDeleted)
        {
            query = query.Where(u => !u.IsDeleted);
        }

        var entities = await query.OrderBy(u => u.Username).ToListAsync();
        return Ok(entities.Select(UserDto.FromEntity).ToList());
    }

    [HttpGet("enrolled")]
    public async Task<ActionResult<List<UserDto>>> GetEnrolledUsers()
    {
        var entities = await _db.Users
            .AsNoTracking()
            .Where(u => !u.IsDeleted && !u.IsLocked)
            .OrderBy(u => u.Username)
            .ToListAsync();

        var enrolled = entities
            .Select(UserDto.FromEntity)
            .Where(u => u.FaceEmbeddings.Length > 0)
            .ToList();

        return Ok(enrolled);
    }

    [HttpGet("{username}")]
    public async Task<ActionResult<UserDto>> GetUser(string username)
    {
        var normalized = username.Trim().ToLowerInvariant();
        var user = await _db.Users
            .AsNoTracking()
            .FirstOrDefaultAsync(u => u.Username.ToLower() == normalized);

        if (user == null)
        {
            return NotFound(new ActionResultDto(false, "Không tìm thấy tài khoản."));
        }

        return Ok(UserDto.FromEntity(user));
    }

    [HttpPost]
    public async Task<ActionResult<ActionResultDto>> CreateUser([FromBody] CreateUserRequest request)
    {
        var uname = (request.Username ?? string.Empty).Trim();
        var unameLower = uname.ToLowerInvariant();
        var code = (request.StudentCode ?? string.Empty).Trim();
        var codeLower = code.ToLowerInvariant();
        var fullName = (request.FullName ?? string.Empty).Trim();
        var role = string.IsNullOrWhiteSpace(request.Role) ? "Công nhân / Sinh viên" : request.Role.Trim();

        if (string.IsNullOrEmpty(unameLower) || string.IsNullOrEmpty(request.Password) || string.IsNullOrEmpty(fullName))
        {
            return Ok(new ActionResultDto(false, "Vui lòng điền đầy đủ tài khoản, mật khẩu và họ tên."));
        }

        if (await _db.Users.AnyAsync(u => u.Username.ToLower() == unameLower))
        {
            return Ok(new ActionResultDto(false, "Tên đăng nhập đã tồn tại."));
        }

        if (!string.IsNullOrEmpty(codeLower) &&
            await _db.Users.AnyAsync(u => !u.IsDeleted && u.StudentCode.ToLower() == codeLower))
        {
            return Ok(new ActionResultDto(false, "Mã nhân sự / SV đã tồn tại."));
        }

        var hourlyRate = request.HourlyRate is > 0
            ? request.HourlyRate.Value
            : UserDto.DefaultHourlyRateForRole(role);

        var entity = new UserEntity
        {
            Username = unameLower,
            Password = request.Password,
            FullName = fullName,
            StudentCode = code,
            Role = role,
            HourlyRate = hourlyRate,
            IsLocked = request.IsLocked,
            LockReason = string.IsNullOrWhiteSpace(request.LockReason) ? null : request.LockReason.Trim(),
            IsDeleted = false,
            FaceImagePath = request.FaceImagePath,
            FaceEmbeddingsJson = UserDto.SerializeEmbeddings(request.FaceEmbeddings)
        };

        _db.Users.Add(entity);
        await _db.SaveChangesAsync();

        return Ok(new ActionResultDto(true, "Đã thêm tài khoản mới thành công."));
    }

    [HttpPut("{username}")]
    public async Task<ActionResult<ActionResultDto>> UpdateUser(string username, [FromBody] UpdateUserRequest request)
    {
        var unameLower = username.Trim().ToLowerInvariant();
        var user = await _db.Users.FirstOrDefaultAsync(u => u.Username.ToLower() == unameLower);
        if (user == null)
        {
            return Ok(new ActionResultDto(false, "Không tìm thấy tài khoản cần cập nhật."));
        }

        var code = (request.StudentCode ?? string.Empty).Trim();
        var codeLower = code.ToLowerInvariant();

        if (!string.IsNullOrEmpty(codeLower))
        {
            var duplicateCode = await _db.Users.AnyAsync(u =>
                !u.IsDeleted &&
                u.Username.ToLower() != unameLower &&
                u.StudentCode.ToLower() == codeLower);

            if (duplicateCode)
            {
                return Ok(new ActionResultDto(false, "Mã nhân sự / SV bị trùng với tài khoản khác."));
            }
        }

        if (!string.IsNullOrEmpty(request.Password))
        {
            user.Password = request.Password;
        }
        if (!string.IsNullOrWhiteSpace(request.FullName))
        {
            user.FullName = request.FullName.Trim();
        }
        user.StudentCode = code;
        if (!string.IsNullOrWhiteSpace(request.Role))
        {
            user.Role = request.Role.Trim();
        }
        if (request.HourlyRate is > 0)
        {
            user.HourlyRate = request.HourlyRate.Value;
        }
        if (request.IsLocked.HasValue)
        {
            user.IsLocked = request.IsLocked.Value;
            user.LockReason = request.IsLocked.Value
                ? (string.IsNullOrWhiteSpace(request.LockReason) ? user.LockReason : request.LockReason.Trim())
                : null;
        }
        if (request.IsDeleted.HasValue)
        {
            user.IsDeleted = request.IsDeleted.Value;
        }
        if (request.FaceImagePath != null)
        {
            user.FaceImagePath = request.FaceImagePath;
        }
        if (request.FaceEmbeddings != null)
        {
            user.FaceEmbeddingsJson = UserDto.SerializeEmbeddings(request.FaceEmbeddings);
        }

        await _db.SaveChangesAsync();
        return Ok(new ActionResultDto(true, "Đã cập nhật thông tin tài khoản."));
    }

    [HttpPut("{username}/face")]
    public async Task<ActionResult<UserDto>> UpdateUserFace(string username, [FromBody] UpdateFaceRequest request)
    {
        var unameLower = username.Trim().ToLowerInvariant();
        var user = await _db.Users.FirstOrDefaultAsync(u => u.Username.ToLower() == unameLower);
        if (user == null)
        {
            return NotFound(new ActionResultDto(false, "Không tìm thấy tài khoản."));
        }

        user.FaceEmbeddingsJson = UserDto.SerializeEmbeddings(request.FaceEmbeddings);
        if (!string.IsNullOrWhiteSpace(request.FaceImagePath))
        {
            user.FaceImagePath = request.FaceImagePath.Trim();
        }

        await _db.SaveChangesAsync();
        return Ok(UserDto.FromEntity(user));
    }

    [HttpDelete("{username}/face")]
    public async Task<ActionResult<ActionResultDto>> ClearUserFace(string username)
    {
        var unameLower = username.Trim().ToLowerInvariant();
        var user = await _db.Users.FirstOrDefaultAsync(u => u.Username.ToLower() == unameLower);
        if (user == null)
        {
            return Ok(new ActionResultDto(false, "Không tìm thấy tài khoản."));
        }

        user.FaceEmbeddingsJson = "[]";
        user.FaceImagePath = null;
        await _db.SaveChangesAsync();

        return Ok(new ActionResultDto(true, $"Đã xóa dữ liệu khuôn mặt của {user.FullName}."));
    }

    [HttpPut("{username}/lock")]
    public async Task<ActionResult<ActionResultDto>> LockUser(string username, [FromBody] LockUserRequest request)
    {
        var targetLower = username.Trim().ToLowerInvariant();
        var adminLower = (request.CurrentAdminUsername ?? string.Empty).Trim().ToLowerInvariant();

        if (request.Lock && targetLower == adminLower)
        {
            return Ok(new ActionResultDto(false, "Không thể tự khóa tài khoản đang đăng nhập."));
        }

        var user = await _db.Users.FirstOrDefaultAsync(u => u.Username.ToLower() == targetLower);
        if (user == null)
        {
            return Ok(new ActionResultDto(false, "Không tìm thấy tài khoản."));
        }

        user.IsLocked = request.Lock;
        user.LockReason = request.Lock
            ? (string.IsNullOrWhiteSpace(request.Reason) ? null : request.Reason.Trim())
            : null;

        await _db.SaveChangesAsync();

        return Ok(new ActionResultDto(
            true,
            request.Lock
                ? $"Đã khóa tài khoản {user.Username}."
                : $"Đã mở khóa tài khoản {user.Username}."));
    }

    [HttpDelete("{username}")]
    public async Task<ActionResult<ActionResultDto>> DeleteUser(string username, [FromQuery] string? currentAdminUsername)
    {
        var targetLower = username.Trim().ToLowerInvariant();
        var adminLower = (currentAdminUsername ?? string.Empty).Trim().ToLowerInvariant();

        if (!string.IsNullOrEmpty(adminLower) && targetLower == adminLower)
        {
            return Ok(new ActionResultDto(false, "Không thể tự xóa tài khoản đang đăng nhập."));
        }

        var user = await _db.Users.FirstOrDefaultAsync(u => u.Username.ToLower() == targetLower);
        if (user == null)
        {
            return Ok(new ActionResultDto(false, "Không tìm thấy tài khoản."));
        }

        if (UserDto.IsAdminAccount(user) && !user.IsLocked)
        {
            var allUsers = await _db.Users.AsNoTracking().Where(u => !u.IsDeleted && !u.IsLocked).ToListAsync();
            var activeAdmins = allUsers.Count(UserDto.IsAdminAccount);
            if (activeAdmins <= 1)
            {
                return Ok(new ActionResultDto(false, "Phải giữ lại ít nhất 1 tài khoản Admin đang hoạt động."));
            }
        }

        var historyCount = await _db.AttendanceRecords.CountAsync(r => r.Username.ToLower() == targetLower);
        if (historyCount > 0)
        {
            user.IsDeleted = true;
            user.IsLocked = true;
            user.LockReason = "Tài khoản đã bị xóa";
            user.FaceImagePath = null;
            user.FaceEmbeddingsJson = "[]";
            await _db.SaveChangesAsync();

            return Ok(new ActionResultDto(
                true,
                $"Đã xóa tài khoản {user.FullName} (giữ lại {historyCount} bản ghi lịch sử để không sai bảng lương)."));
        }

        _db.Users.Remove(user);
        await _db.SaveChangesAsync();

        return Ok(new ActionResultDto(true, $"Đã xóa vĩnh viễn tài khoản {user.FullName}."));
    }
}

using DiemDanhApi.Data;
using DiemDanhApi.Models;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace DiemDanhApi.Controllers;

[ApiController]
[Route("api/attendance")]
public class AttendanceController : ControllerBase
{
    private readonly AppDbContext _db;

    public AttendanceController(AppDbContext db)
    {
        _db = db;
    }

    [HttpGet]
    public async Task<ActionResult<List<AttendanceRecord>>> GetAttendance([FromQuery] string? username)
    {
        var query = _db.AttendanceRecords.AsNoTracking();
        if (!string.IsNullOrWhiteSpace(username))
        {
            var normalized = username.Trim().ToLowerInvariant();
            query = query.Where(r => r.Username.ToLower() == normalized);
        }

        var records = await query
            .OrderByDescending(r => r.Timestamp)
            .ToListAsync();

        return Ok(records);
    }

    [HttpPost]
    public async Task<ActionResult<AttendanceRecord>> CreateAttendance([FromBody] AttendanceRecord record)
    {
        var nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        if (string.IsNullOrWhiteSpace(record.Id))
        {
            record.Id = $"ATT-{nowMs}";
        }
        if (record.Timestamp <= 0)
        {
            record.Timestamp = nowMs;
        }
        if (string.IsNullOrWhiteSpace(record.VerificationMethod))
        {
            record.VerificationMethod = "FACE_ID_1N";
        }
        record.CheckInPhotoPath ??= string.Empty;

        if (await _db.AttendanceRecords.AnyAsync(r => r.Id == record.Id))
        {
            return Conflict(new ActionResultDto(false, $"Bản ghi chấm công {record.Id} đã tồn tại."));
        }

        _db.AttendanceRecords.Add(record);
        await _db.SaveChangesAsync();

        return Ok(record);
    }

    [HttpPut("{id}")]
    public async Task<ActionResult<AttendanceRecord>> UpdateAttendance(string id, [FromBody] AttendanceRecord updated)
    {
        var existing = await _db.AttendanceRecords.FirstOrDefaultAsync(r => r.Id == id);
        if (existing == null)
        {
            return NotFound(new ActionResultDto(false, "Không tìm thấy bản ghi chấm công."));
        }

        if (!string.IsNullOrWhiteSpace(updated.SessionId)) existing.SessionId = updated.SessionId;
        if (!string.IsNullOrWhiteSpace(updated.SessionTitle)) existing.SessionTitle = updated.SessionTitle;
        if (updated.Timestamp > 0) existing.Timestamp = updated.Timestamp;
        existing.CheckOutTime = updated.CheckOutTime;
        existing.CheckInPhotoPath = updated.CheckInPhotoPath ?? existing.CheckInPhotoPath;
        if (!string.IsNullOrWhiteSpace(updated.VerificationMethod)) existing.VerificationMethod = updated.VerificationMethod;
        existing.MatchScore = updated.MatchScore ?? existing.MatchScore;
        existing.CheckInLatitude = updated.CheckInLatitude ?? existing.CheckInLatitude;
        existing.CheckInLongitude = updated.CheckInLongitude ?? existing.CheckInLongitude;
        existing.CheckInAddress = updated.CheckInAddress ?? existing.CheckInAddress;
        existing.CheckOutLatitude = updated.CheckOutLatitude ?? existing.CheckOutLatitude;
        existing.CheckOutLongitude = updated.CheckOutLongitude ?? existing.CheckOutLongitude;
        existing.CheckOutAddress = updated.CheckOutAddress ?? existing.CheckOutAddress;
        if (updated.HourlyRate > 0) existing.HourlyRate = updated.HourlyRate;
        existing.IsManualEdited = updated.IsManualEdited;
        existing.Note = updated.Note;

        await _db.SaveChangesAsync();
        return Ok(existing);
    }

    [HttpPost("kiosk-scan")]
    public async Task<ActionResult<KioskScanResponse>> KioskScan([FromBody] KioskScanRequest request)
    {
        var unameLower = (request.Username ?? string.Empty).Trim().ToLowerInvariant();
        var user = await _db.Users
            .AsNoTracking()
            .FirstOrDefaultAsync(u => u.Username.ToLower() == unameLower && !u.IsDeleted);

        if (user == null)
        {
            return NotFound(new ActionResultDto(false, "Không tìm thấy tài khoản nhân viên."));
        }

        if (user.IsLocked)
        {
            return BadRequest(new ActionResultDto(false, "Tài khoản đang bị khóa, không thể chấm công."));
        }

        var now = DateTimeOffset.Now;
        var nowMs = now.ToUnixTimeMilliseconds();
        var today = now.Date;

        var userRecords = await _db.AttendanceRecords
            .Where(r => r.Username.ToLower() == unameLower)
            .OrderByDescending(r => r.Timestamp)
            .ToListAsync();

        var todayRecords = userRecords
            .Where(r => DateTimeOffset.FromUnixTimeMilliseconds(r.Timestamp).ToLocalTime().Date == today)
            .ToList();

        var latestToday = todayRecords.FirstOrDefault();
        if (latestToday != null)
        {
            var lastActionMs = latestToday.CheckOutTime ?? latestToday.Timestamp;
            var elapsedMs = nowMs - lastActionMs;
            if (elapsedMs >= 0 && elapsedMs < 15000)
            {
                var remainSec = Math.Ceiling((15000 - elapsedMs) / 1000.0);
                return StatusCode(429, new
                {
                    message = $"Vui lòng chờ {remainSec} giây trước khi quét lại.",
                    record = latestToday
                });
            }
        }

        var openShift = todayRecords.FirstOrDefault(r => r.CheckOutTime == null);
        if (openShift != null)
        {
            openShift.CheckOutTime = nowMs;
            openShift.CheckOutLatitude = request.Latitude;
            openShift.CheckOutLongitude = request.Longitude;
            openShift.CheckOutAddress = request.Address;
            await _db.SaveChangesAsync();

            return Ok(new KioskScanResponse(
                "check_out",
                $"Check-out thành công cho {user.FullName}.",
                openShift));
        }

        var newRecord = new AttendanceRecord
        {
            Id = $"ATT-{nowMs}",
            Username = user.Username,
            FullName = user.FullName,
            StudentCode = user.StudentCode,
            SessionId = $"CA-{now:yyyy-MM-dd}",
            SessionTitle = $"Ca làm việc {now:dd/MM/yyyy}",
            Timestamp = nowMs,
            CheckInPhotoPath = request.CheckInPhotoPath ?? string.Empty,
            VerificationMethod = "FACE_ID_1N",
            MatchScore = request.MatchScore,
            CheckInLatitude = request.Latitude,
            CheckInLongitude = request.Longitude,
            CheckInAddress = request.Address,
            HourlyRate = user.HourlyRate,
            IsManualEdited = false
        };

        _db.AttendanceRecords.Add(newRecord);
        await _db.SaveChangesAsync();

        return Ok(new KioskScanResponse(
            "check_in",
            $"Check-in thành công cho {user.FullName}.",
            newRecord));
    }
}

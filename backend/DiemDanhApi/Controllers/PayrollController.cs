using DiemDanhApi.Data;
using DiemDanhApi.Models;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace DiemDanhApi.Controllers;

[ApiController]
[Route("api/payroll")]
public class PayrollController : ControllerBase
{
    private readonly AppDbContext _db;

    public PayrollController(AppDbContext db)
    {
        _db = db;
    }

    [HttpGet("config")]
    public async Task<ActionResult<PayrollConfig>> GetConfig()
    {
        var config = await _db.PayrollConfigs.AsNoTracking().FirstOrDefaultAsync(c => c.Id == 1);
        return Ok(config ?? new PayrollConfig());
    }

    [HttpPut("config")]
    public async Task<ActionResult<PayrollConfig>> UpdateConfig([FromBody] PayrollConfig request)
    {
        var config = await _db.PayrollConfigs.FirstOrDefaultAsync(c => c.Id == 1);
        if (config == null)
        {
            config = new PayrollConfig { Id = 1 };
            _db.PayrollConfigs.Add(config);
        }

        if (request.StandardHoursPerDay > 0)
        {
            config.StandardHoursPerDay = request.StandardHoursPerDay;
        }
        if (request.OvertimeMultiplier > 0)
        {
            config.OvertimeMultiplier = request.OvertimeMultiplier;
        }

        await _db.SaveChangesAsync();
        return Ok(config);
    }

    [HttpGet("locks")]
    public async Task<ActionResult<List<string>>> GetLockedPeriods()
    {
        var keys = await _db.LockedPeriods
            .AsNoTracking()
            .OrderBy(p => p.PeriodKey)
            .Select(p => p.PeriodKey)
            .ToListAsync();

        return Ok(keys);
    }

    [HttpPost("locks")]
    public async Task<ActionResult<List<string>>> SetPeriodLock([FromBody] ToggleLockPeriodRequest request)
    {
        var key = (request.PeriodKey ?? string.Empty).Trim();
        if (string.IsNullOrEmpty(key))
        {
            return BadRequest(new ActionResultDto(false, "periodKey không được để trống."));
        }

        var existing = await _db.LockedPeriods.FirstOrDefaultAsync(p => p.PeriodKey == key);
        if (request.Lock && existing == null)
        {
            _db.LockedPeriods.Add(new LockedPeriod { PeriodKey = key });
            await _db.SaveChangesAsync();
        }
        else if (!request.Lock && existing != null)
        {
            _db.LockedPeriods.Remove(existing);
            await _db.SaveChangesAsync();
        }

        var allKeys = await _db.LockedPeriods
            .AsNoTracking()
            .OrderBy(p => p.PeriodKey)
            .Select(p => p.PeriodKey)
            .ToListAsync();

        return Ok(allKeys);
    }

    [HttpGet("edit-requests")]
    public async Task<ActionResult<List<AttendanceEditRequest>>> GetEditRequests()
    {
        var requests = await _db.AttendanceEditRequests
            .AsNoTracking()
            .OrderByDescending(r => r.CreatedAt)
            .ToListAsync();

        return Ok(requests);
    }

    [HttpPost("edit-requests")]
    public async Task<ActionResult<AttendanceEditRequest>> CreateEditRequest([FromBody] AttendanceEditRequest request)
    {
        var nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        if (string.IsNullOrWhiteSpace(request.Id))
        {
            request.Id = $"REQ-{nowMs}";
        }
        if (request.CreatedAt <= 0)
        {
            request.CreatedAt = nowMs;
        }
        if (string.IsNullOrWhiteSpace(request.Status))
        {
            request.Status = "pending";
        }
        if (string.IsNullOrWhiteSpace(request.ManagerUsername))
        {
            request.ManagerUsername = "ql001";
        }

        _db.AttendanceEditRequests.Add(request);
        await _db.SaveChangesAsync();

        return Ok(request);
    }

    [HttpPut("edit-requests/{id}/review")]
    public async Task<ActionResult<ActionResultDto>> ReviewEditRequest(string id, [FromBody] ReviewEditRequestDto body)
    {
        var req = await _db.AttendanceEditRequests.FirstOrDefaultAsync(r => r.Id == id);
        if (req == null)
        {
            return Ok(new ActionResultDto(false, "Không tìm thấy đơn chỉnh sửa."));
        }

        if (!string.Equals(req.Status, "pending", StringComparison.OrdinalIgnoreCase))
        {
            return Ok(new ActionResultDto(false, "Đơn này đã được xử lý trước đó."));
        }

        req.Status = body.Approve ? "approved" : "rejected";
        req.AdminNote = string.IsNullOrWhiteSpace(body.AdminNote) ? null : body.AdminNote.Trim();
        req.ReviewedAt = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

        if (body.Approve)
        {
            var record = await _db.AttendanceRecords.FirstOrDefaultAsync(r => r.Id == req.RecordId);
            if (record != null)
            {
                record.Timestamp = req.RequestedCheckIn;
                record.CheckOutTime = req.RequestedCheckOut;
                record.IsManualEdited = true;
                record.Note = $"Admin duyệt đơn: {req.Reason}";
            }
        }

        await _db.SaveChangesAsync();

        return Ok(new ActionResultDto(
            true,
            body.Approve
                ? "Đã duyệt đơn và cập nhật thời gian chấm công!"
                : "Đã từ chối đơn chỉnh sửa."));
    }
}

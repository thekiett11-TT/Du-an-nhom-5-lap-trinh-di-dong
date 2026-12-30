using System.Text.Json;

namespace DiemDanhApi.Models;

public class UserDto
{
    public string Username { get; set; } = string.Empty;
    public string Password { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public string StudentCode { get; set; } = string.Empty;
    public string Role { get; set; } = "Công nhân / Sinh viên";
    public double HourlyRate { get; set; } = 50000;
    public bool IsLocked { get; set; }
    public string? LockReason { get; set; }
    public bool IsDeleted { get; set; }
    public string? FaceImagePath { get; set; }
    public double[][] FaceEmbeddings { get; set; } = [];

    public static double DefaultHourlyRateForRole(string role) => role switch
    {
        "Admin" => 100000,
        "Quản lý" or "Giảng viên" => 80000,
        _ => 50000
    };

    public static bool IsAdminAccount(UserEntity u) =>
        string.Equals(u.Role, "Admin", StringComparison.OrdinalIgnoreCase) ||
        string.Equals(u.Username, "admin", StringComparison.OrdinalIgnoreCase);

    public static double[][] ParseEmbeddings(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return [];
        try
        {
            return JsonSerializer.Deserialize<double[][]>(json) ?? [];
        }
        catch
        {
            return [];
        }
    }

    public static string SerializeEmbeddings(double[][]? embeddings) =>
        JsonSerializer.Serialize(embeddings ?? []);

    public static UserDto FromEntity(UserEntity entity) => new()
    {
        Username = entity.Username,
        Password = entity.Password,
        FullName = entity.FullName,
        StudentCode = entity.StudentCode,
        Role = entity.Role,
        HourlyRate = entity.HourlyRate,
        IsLocked = entity.IsLocked,
        LockReason = entity.LockReason,
        IsDeleted = entity.IsDeleted,
        FaceImagePath = entity.FaceImagePath,
        FaceEmbeddings = ParseEmbeddings(entity.FaceEmbeddingsJson)
    };
}

public record LoginRequest(string Username, string Password);

public record LoginResponse(UserDto? User, string? ErrorMessage);

public record ActionResultDto(bool Success, string Message);

public class CreateUserRequest
{
    public string Username { get; set; } = string.Empty;
    public string Password { get; set; } = string.Empty;
    public string FullName { get; set; } = string.Empty;
    public string StudentCode { get; set; } = string.Empty;
    public string Role { get; set; } = "Công nhân / Sinh viên";
    public double? HourlyRate { get; set; }
    public bool IsLocked { get; set; }
    public string? LockReason { get; set; }
    public string? FaceImagePath { get; set; }
    public double[][]? FaceEmbeddings { get; set; }
}

public class UpdateUserRequest
{
    public string? Password { get; set; }
    public string FullName { get; set; } = string.Empty;
    public string StudentCode { get; set; } = string.Empty;
    public string Role { get; set; } = "Công nhân / Sinh viên";
    public double? HourlyRate { get; set; }
    public bool? IsLocked { get; set; }
    public string? LockReason { get; set; }
    public bool? IsDeleted { get; set; }
    public string? FaceImagePath { get; set; }
    public double[][]? FaceEmbeddings { get; set; }
}

public class UpdateFaceRequest
{
    public double[][] FaceEmbeddings { get; set; } = [];
    public string? FaceImagePath { get; set; }
}

public class LockUserRequest
{
    public bool Lock { get; set; }
    public string? Reason { get; set; }
    public string CurrentAdminUsername { get; set; } = string.Empty;
}

public class KioskScanRequest
{
    public string Username { get; set; } = string.Empty;
    public double? MatchScore { get; set; }
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public string? Address { get; set; }
    public string? CheckInPhotoPath { get; set; }
}

public record KioskScanResponse(string Action, string Message, AttendanceRecord Record);

public class ToggleLockPeriodRequest
{
    public string PeriodKey { get; set; } = string.Empty;
    public bool Lock { get; set; }
}

public class ReviewEditRequestDto
{
    public bool Approve { get; set; }
    public string? AdminNote { get; set; }
}

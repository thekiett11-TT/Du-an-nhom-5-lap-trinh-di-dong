using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;
using System.Text.Json.Serialization;

namespace DiemDanhApi.Models;

[Table("Users")]
public class UserEntity
{
    [Key]
    [MaxLength(100)]
    public string Username { get; set; } = string.Empty;

    [Required]
    [MaxLength(200)]
    public string Password { get; set; } = string.Empty;

    [Required]
    [MaxLength(200)]
    public string FullName { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string StudentCode { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string Role { get; set; } = "Công nhân / Sinh viên";

    public double HourlyRate { get; set; } = 50000;

    public bool IsLocked { get; set; }

    [MaxLength(500)]
    public string? LockReason { get; set; }

    public bool IsDeleted { get; set; }

    [MaxLength(1000)]
    public string? FaceImagePath { get; set; }

    [Column(TypeName = "nvarchar(max)")]
    public string FaceEmbeddingsJson { get; set; } = "[]";
}

[Table("AttendanceRecords")]
public class AttendanceRecord
{
    [Key]
    [MaxLength(100)]
    public string Id { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string Username { get; set; } = string.Empty;

    [Required]
    [MaxLength(200)]
    public string FullName { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string StudentCode { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string SessionId { get; set; } = string.Empty;

    [Required]
    [MaxLength(200)]
    public string SessionTitle { get; set; } = string.Empty;

    public long Timestamp { get; set; }

    public long? CheckOutTime { get; set; }

    [MaxLength(1000)]
    public string CheckInPhotoPath { get; set; } = string.Empty;

    [MaxLength(100)]
    public string VerificationMethod { get; set; } = "FACE_ID_1N";

    public double? MatchScore { get; set; }

    public double? CheckInLatitude { get; set; }
    public double? CheckInLongitude { get; set; }

    [MaxLength(500)]
    public string? CheckInAddress { get; set; }

    public double? CheckOutLatitude { get; set; }
    public double? CheckOutLongitude { get; set; }

    [MaxLength(500)]
    public string? CheckOutAddress { get; set; }

    public double HourlyRate { get; set; } = 50000;

    public bool IsManualEdited { get; set; }

    [MaxLength(1000)]
    public string? Note { get; set; }
}

[Table("PayrollConfigs")]
public class PayrollConfig
{
    [Key]
    [DatabaseGenerated(DatabaseGeneratedOption.None)]
    [JsonIgnore]
    public int Id { get; set; } = 1;

    public double StandardHoursPerDay { get; set; } = 8.0;

    public double OvertimeMultiplier { get; set; } = 1.5;
}

[Table("LockedPeriods")]
public class LockedPeriod
{
    [Key]
    [MaxLength(20)]
    public string PeriodKey { get; set; } = string.Empty;
}

[Table("AttendanceEditRequests")]
public class AttendanceEditRequest
{
    [Key]
    [MaxLength(100)]
    public string Id { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string RecordId { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string Username { get; set; } = string.Empty;

    [Required]
    [MaxLength(200)]
    public string FullName { get; set; } = string.Empty;

    [Required]
    [MaxLength(100)]
    public string StudentCode { get; set; } = string.Empty;

    [MaxLength(20)]
    public string PeriodKey { get; set; } = string.Empty;

    [MaxLength(100)]
    public string ManagerUsername { get; set; } = "ql001";

    public long OriginalCheckIn { get; set; }
    public long? OriginalCheckOut { get; set; }

    public long RequestedCheckIn { get; set; }
    public long? RequestedCheckOut { get; set; }

    [MaxLength(1000)]
    public string Reason { get; set; } = string.Empty;

    [MaxLength(30)]
    public string Status { get; set; } = "pending";

    [MaxLength(1000)]
    public string? AdminNote { get; set; }

    public long CreatedAt { get; set; }
    public long? ReviewedAt { get; set; }
}

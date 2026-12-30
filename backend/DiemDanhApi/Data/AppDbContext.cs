using DiemDanhApi.Models;
using Microsoft.EntityFrameworkCore;

namespace DiemDanhApi.Data;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options)
    {
    }

    public DbSet<UserEntity> Users => Set<UserEntity>();
    public DbSet<AttendanceRecord> AttendanceRecords => Set<AttendanceRecord>();
    public DbSet<PayrollConfig> PayrollConfigs => Set<PayrollConfig>();
    public DbSet<LockedPeriod> LockedPeriods => Set<LockedPeriod>();
    public DbSet<AttendanceEditRequest> AttendanceEditRequests => Set<AttendanceEditRequest>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<AttendanceRecord>()
            .HasIndex(r => r.Username);

        modelBuilder.Entity<AttendanceRecord>()
            .HasIndex(r => r.Timestamp);

        modelBuilder.Entity<AttendanceEditRequest>()
            .HasIndex(r => r.CreatedAt);
    }

    public static void InitializeAndSeed(AppDbContext db)
    {
        db.Database.EnsureCreated();

        if (!db.Users.Any())
        {
            db.Users.AddRange(
                new UserEntity
                {
                    Username = "sv001",
                    Password = "123456",
                    FullName = "Nguyễn Văn An",
                    StudentCode = "SV2026001",
                    Role = "Công nhân / Sinh viên",
                    HourlyRate = 50000
                },
                new UserEntity
                {
                    Username = "sv002",
                    Password = "123456",
                    FullName = "Trần Thị Bình",
                    StudentCode = "SV2026002",
                    Role = "Công nhân / Sinh viên",
                    HourlyRate = 55000
                },
                new UserEntity
                {
                    Username = "ql001",
                    Password = "123456",
                    FullName = "Phạm Quốc Hùng",
                    StudentCode = "QL001",
                    Role = "Quản lý",
                    HourlyRate = 80000
                },
                new UserEntity
                {
                    Username = "admin",
                    Password = "123456",
                    FullName = "Lê Minh Tuấn",
                    StudentCode = "AD001",
                    Role = "Admin",
                    HourlyRate = 100000
                }
            );
            db.SaveChanges();
        }

        if (!db.PayrollConfigs.Any())
        {
            db.PayrollConfigs.Add(new PayrollConfig
            {
                Id = 1,
                StandardHoursPerDay = 8.0,
                OvertimeMultiplier = 1.5
            });
            db.SaveChanges();
        }
    }
}

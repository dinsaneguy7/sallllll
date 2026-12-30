import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/db/app_database.dart';
import 'package:kiosk_khata/domain/models/models.dart';
import 'package:kiosk_khata/domain/services/queue_engine.dart';

void main() {
  test('setStaffAttendance records historical punch logs (v1.10)', () async {
    final db = InMemoryDatabase();
    final engine = QueueEngine(db);

    const staff = Staff(
      id: 'st_1',
      businessId: 'biz_1',
      name: 'Aarav',
      phone: '9800000001',
      staffCode: 'S-01',
      providesAll: true,
      attendanceStatus: 'leave',
      createdAt: '2026-12-01T00:00:00Z',
      updatedAt: '2026-12-01T00:00:00Z',
    );
    await db.saveStaff(staff);

    // Clock in
    await engine.setStaffAttendance(
      staffId: 'st_1',
      status: 'in',
      source: 'staff',
      now: DateTime(2026, 12, 30, 9, 0),
    );
    // Same status again should NOT duplicate a punch log.
    await engine.setStaffAttendance(
      staffId: 'st_1',
      status: 'in',
      source: 'staff',
      now: DateTime(2026, 12, 30, 9, 5),
    );
    // Break
    await engine.setStaffAttendance(
      staffId: 'st_1',
      status: 'break',
      source: 'staff',
      note: 'Tea break',
      now: DateTime(2026, 12, 30, 12, 0),
    );
    // Back from break
    await engine.setStaffAttendance(
      staffId: 'st_1',
      status: 'in',
      source: 'owner',
      now: DateTime(2026, 12, 30, 12, 20),
    );
    // Leave
    await engine.setStaffAttendance(
      staffId: 'st_1',
      status: 'leave',
      source: 'staff',
      now: DateTime(2026, 12, 30, 18, 0),
    );

    final logs = await db.getAttendanceLogs(staffId: 'st_1');
    expect(logs.length, 4);
    // Sorted newest first
    expect(logs.first.status, 'leave');
    expect(logs.first.previousStatus, 'in');
    expect(logs[1].status, 'in');
    expect(logs[1].source, 'owner');
    expect(logs[2].status, 'break');
    expect(logs[2].note, 'Tea break');
    expect(logs.last.status, 'in');
    expect(logs.last.previousStatus, 'leave');

    // JSON round-trip
    final copy = AttendanceLog.fromJson(logs[2].toJson());
    expect(copy.id, logs[2].id);
    expect(copy.status, 'break');
    expect(copy.note, 'Tea break');
    expect(copy.serviceDate, '2026-12-30');
  });
}

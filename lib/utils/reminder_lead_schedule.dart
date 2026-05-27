const Set<int> kAllowedReminderLeadDays = {1, 3, 7};

int reminderYellowUpperBound(int leadDays) {
  switch (leadDays) {
    case 1:
      return 2;
    case 3:
      return 4;
    case 7:
      return 3;
    default:
      return 3;
  }
}

bool isSoonBucketForAggregate(int daysToExpiry, int leadDays) {
  if (daysToExpiry < 0) {
    return false;
  }
  if (daysToExpiry == leadDays) {
    return false;
  }
  return daysToExpiry <= reminderYellowUpperBound(leadDays);
}

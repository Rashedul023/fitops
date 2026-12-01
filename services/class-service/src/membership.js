// Direct service-to-service call: does this member have an active plan?
const MEMBERSHIP_URL = process.env.MEMBERSHIP_URL || 'http://localhost:8002';

export class MembershipUnavailable extends Error {}

export async function hasActivePlan(memberId) {
  let res;
  try {
    res = await fetch(`${MEMBERSHIP_URL}/internal/members/${memberId}/active`, {
      signal: AbortSignal.timeout(3000), // never let a slow dependency hang a booking
    });
  } catch (err) {
    throw new MembershipUnavailable(err.message);
  }
  if (!res.ok) throw new MembershipUnavailable(`membership-service answered ${res.status}`);
  const body = await res.json();
  return body.active === true;
}

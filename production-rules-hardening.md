# TARGET: live unique-agency-e3877 rules read from Firebase Console on 20 Dec 2026.
# NOT a complete ruleset. Apply these replacements to exact current rules after
# exporting a backup and passing role/transaction emulator regression tests.
# Keep Admin-only invoice counter, stock and payment writes. Receptionist native
# finalization uses the opt-in authenticated server transaction and does not need
# direct stock or counter permissions.
#
# 1. Replace the orderEditable function body:
#    return data.status in ['Pending', 'Confirmed']
#      && data.get('finalBillGenerated', false) == false
#      && data.get('stockDeducted', false) == false
#      && !(data.get('deliveryStatus', '') in ['Picked Up', 'Delivered'])
#      && data.get('autoBillState', '') != 'Scheduled';
#
# 2. In validOrderEdit and validCancellation, immediately after
#    "&& orderEditable(old)" add these role/ownership restrictions:
#    && (isManager()
#        || (old.status == 'Pending'
#            && old.get('createdBy', '') == request.auth.uid))
#    This prevents Salesman/Delivery Boy from changing confirmed orders and
#    prevents non-managers from changing someone else's pending order.
#
# 3. In validAdminBilling replace
#    && old.get('deliveryStatus', '') != 'Delivered'
#    with
#    && !(old.get('deliveryStatus', '') in ['Picked Up', 'Delivered'])
#    && old.get('autoBillState', '') != 'Scheduled'
#
# 4. In validAssignment, validPickup, validDelivery, validAdminPaymentUpdate
#    and validPendingPayment / validPaymentReview, require both finalBillGenerated
#    and stockDeducted before assigning, delivering or accepting approved money.
#    Audit legacy invoices with inconsistent flags first; do not mass-update flags
#    or stock quantities. Existing Admin-only approval rule remains unchanged.
#
# No rule publication or production mutation has been performed.

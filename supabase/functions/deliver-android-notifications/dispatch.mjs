export async function deliverBatch({claim, finish, send}) {
  const deliveries = await claim();
  let sent = 0, retry = 0, invalid = 0;
  // Process a small, leased batch; a failed acknowledgement can be retried safely.
  await Promise.all(deliveries.map(async (item) => {
    let outcome = 'retry';
    try {
      const response = await send({
        message: {
          fid: item.installation_id,
          notification: {title: 'EnableWork+', body: 'You have a new update. Open your inbox to view it.'},
          data: {screen: 'inbox', recipient_id: item.recipient_id},
          android: {ttl: '3600s', notification: {tag: item.notification_id, visibility: 'PRIVATE'}},
        },
      });
      if (response.ok) {
        outcome = 'sent';
      } else {
        const result = await response.json();
        if (result.error?.details?.some((d) => d.errorCode === 'UNREGISTERED')) outcome = 'expired_fid';
      }
    } catch { /* A transport failure leaves the delivery retryable. */ }
    await finish(item.delivery_id, item.attempt, outcome);
    if (outcome === 'sent') sent++;
    else if (outcome === 'expired_fid') invalid++;
    else retry++;
  }));
  return {sent, retry, invalid};
}

// One JSON object per line on stdout, same shape as the Python services.
const SERVICE = process.env.SERVICE_NAME || 'class-service';

function write(level, message, extra = {}) {
  console.log(JSON.stringify({
    time: new Date().toISOString(),
    level,
    service: SERVICE,
    message,
    ...extra,
  }));
}

export const log = {
  info: (msg, extra) => write('INFO', msg, extra),
  warn: (msg, extra) => write('WARNING', msg, extra),
  error: (msg, extra) => write('ERROR', msg, extra),
};

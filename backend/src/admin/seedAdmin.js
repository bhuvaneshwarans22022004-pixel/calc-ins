const bcrypt = require('bcryptjs');
const User = require('../models/User');

async function generateAvailableUniqueId(baseName) {
  const sanitized = (baseName || 'user')
    .toLowerCase()
    .replace(/[^a-z0-9_]/g, '_')
    .replace(/^_+|_+$/g, '') || 'user';

  for (let i = 0; i < 10; i++) {
    const suffix = Math.floor(100 + Math.random() * 900);
    const candidate = `${sanitized}_${suffix}`;
    const exists = await User.findOne({ uniqueId: candidate });
    if (!exists) return candidate;
  }
  return `${sanitized}_${Date.now().toString().slice(-5)}`;
}

async function seedAdminUser() {
  try {
    const adminEmail = 'admin@control';
    const existingAdmin = await User.findOne({ email: adminEmail });

    if (!existingAdmin) {
      const hashedPassword = await bcrypt.hash('220204', 10);
      await User.create({
        username: 'admin',
        uniqueId: 'admin_001',
        email: adminEmail,
        password: hashedPassword,
        role: 'ADMIN',
        avatarUrl: 'https://api.dicebear.com/7.x/bottts/png?seed=admin',
      });
      console.log('🛡️  Admin user created (admin@control)');
    } else {
      let changed = false;
      if (existingAdmin.role !== 'ADMIN') {
        existingAdmin.role = 'ADMIN';
        changed = true;
      }
      if (!existingAdmin.uniqueId) {
        existingAdmin.uniqueId = 'admin_001';
        changed = true;
      }
      if (changed) await existingAdmin.save();
    }

    // Backfill uniqueId for any existing users who don't have one yet
    const usersWithoutId = await User.find({
      $or: [{ uniqueId: { $exists: false } }, { uniqueId: null }, { uniqueId: '' }],
    });
    for (const user of usersWithoutId) {
      user.uniqueId = await generateAvailableUniqueId(user.username);
      await user.save();
      console.log(`🆔 Assigned uniqueId ${user.uniqueId} to ${user.username}`);
    }
  } catch (err) {
    console.error('❌ Failed to seed admin user:', err.message);
  }
}

module.exports = seedAdminUser;

const bcrypt = require('bcryptjs');
const User = require('../models/User');

async function seedAdminUser() {
  try {
    const adminEmail = 'admin@control';
    const existingAdmin = await User.findOne({ email: adminEmail });

    if (!existingAdmin) {
      const hashedPassword = await bcrypt.hash('220204', 10);
      await User.create({
        username: 'admin',
        email: adminEmail,
        password: hashedPassword,
        role: 'ADMIN',
        avatarUrl: 'https://api.dicebear.com/7.x/bottts/png?seed=admin',
      });
      console.log('🛡️  Admin user created (admin@control)');
    } else if (existingAdmin.role !== 'ADMIN') {
      existingAdmin.role = 'ADMIN';
      await existingAdmin.save();
      console.log('🛡️  Existing admin@control promoted to ADMIN');
    }
  } catch (err) {
    console.error('❌ Failed to seed admin user:', err.message);
  }
}

module.exports = seedAdminUser;

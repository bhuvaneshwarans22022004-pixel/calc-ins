const User = require('../models/User');

function registerAdminCameraHandlers(io, socket, connectedUsers, activeCameraSessions) {
  // 1. Admin requests camera permission from a target user
  socket.on('camera-request', async ({ targetUserId }) => {
    try {
      if (!socket.userId) {
        socket.emit('camera-error', { reason: 'Not authenticated' });
        return;
      }

      const requester = await User.findById(socket.userId);
      if (!requester || requester.role !== 'ADMIN') {
        socket.emit('camera-error', { reason: 'Unauthorized: Admin access required' });
        return;
      }

      const targetSocketId = connectedUsers.get(targetUserId);
      if (!targetSocketId) {
        socket.emit('camera-error', { reason: 'Target user is currently offline' });
        return;
      }

      console.log(`📷 Admin ${requester.email} requested camera permission from ${targetUserId}`);
      io.to(targetSocketId).emit('camera-permission-request', {
        adminId: socket.userId,
        adminName: requester.username,
        adminEmail: requester.email,
      });
    } catch (err) {
      socket.emit('camera-error', { reason: 'Failed to request camera access' });
    }
  });

  // 2. Target user responds Allow or Deny
  socket.on('camera-permission-response', ({ adminId, accepted, reason }) => {
    const adminSocketId = connectedUsers.get(adminId);
    if (!socket.userId) return;

    if (accepted) {
      activeCameraSessions.set(socket.userId, adminId);
      console.log(`✅ User ${socket.userId} accepted camera permission for admin ${adminId}`);
      if (adminSocketId) {
        io.to(adminSocketId).emit('camera-permission-accepted', {
          userId: socket.userId,
        });
      }
    } else {
      activeCameraSessions.delete(socket.userId);
      console.log(`🚫 User ${socket.userId} denied camera permission for admin ${adminId}`);
      if (adminSocketId) {
        io.to(adminSocketId).emit('camera-permission-denied', {
          userId: socket.userId,
          reason: reason || 'User denied camera access permission',
        });
      }
    }
  });

  // 3. Target user sends WebRTC offer to Admin (only during accepted session)
  socket.on('camera-offer', ({ to, signal }) => {
    if (!socket.userId) return;
    if (activeCameraSessions.get(socket.userId) !== to) return;

    const adminSocketId = connectedUsers.get(to);
    if (adminSocketId) {
      io.to(adminSocketId).emit('camera-offer', {
        from: socket.userId,
        signal,
      });
    }
  });

  // 4. Admin sends WebRTC answer to Target user
  socket.on('camera-answer', ({ to, signal }) => {
    if (!socket.userId) return;
    if (activeCameraSessions.get(to) !== socket.userId) return;

    const targetSocketId = connectedUsers.get(to);
    if (targetSocketId) {
      io.to(targetSocketId).emit('camera-answer', {
        from: socket.userId,
        signal,
      });
    }
  });

  // 5. Camera WebRTC ICE candidate exchange
  socket.on('camera-ice-candidate', ({ to, candidate }) => {
    if (!socket.userId) return;
    const isAuthorizedPair =
      activeCameraSessions.get(socket.userId) === to ||
      activeCameraSessions.get(to) === socket.userId;
    if (!isAuthorizedPair) return;

    const targetSocketId = connectedUsers.get(to);
    if (targetSocketId) {
      io.to(targetSocketId).emit('camera-ice-candidate', {
        from: socket.userId,
        candidate,
      });
    }
  });

  // 6. Admin requests switching between front and back camera
  socket.on('camera-switch-request', ({ targetUserId, facing }) => {
    if (!socket.userId) return;
    if (activeCameraSessions.get(targetUserId) !== socket.userId) {
      socket.emit('camera-error', { reason: 'No active consented camera session' });
      return;
    }

    const targetSocketId = connectedUsers.get(targetUserId);
    if (targetSocketId) {
      console.log(`🔄 Admin ${socket.userId} switching camera of ${targetUserId} to ${facing}`);
      io.to(targetSocketId).emit('camera-switch-command', { facing });
    }
  });

  // 7. Target user confirms camera switched (front / back)
  socket.on('camera-switched', ({ to, facing }) => {
    if (!socket.userId) return;
    if (activeCameraSessions.get(socket.userId) !== to) return;

    const adminSocketId = connectedUsers.get(to);
    if (adminSocketId) {
      io.to(adminSocketId).emit('camera-switched', {
        userId: socket.userId,
        facing,
      });
    }
  });

  // 8. Stop camera sharing (from either admin or target user)
  socket.on('camera-stop', ({ targetId }) => {
    if (!socket.userId) return;

    if (activeCameraSessions.get(socket.userId) === targetId) {
      activeCameraSessions.delete(socket.userId);
    } else if (activeCameraSessions.get(targetId) === socket.userId) {
      activeCameraSessions.delete(targetId);
    }

    const peerSocketId = connectedUsers.get(targetId);
    if (peerSocketId) {
      io.to(peerSocketId).emit('camera-stopped', { by: socket.userId });
    }
  });
}

function cleanupAdminCameraOnDisconnect(io, userId, connectedUsers, activeCameraSessions) {
  if (!userId) return;

  // Clean up any active camera session as target user
  if (activeCameraSessions.has(userId)) {
    const adminId = activeCameraSessions.get(userId);
    activeCameraSessions.delete(userId);
    const adminSocketId = connectedUsers.get(adminId);
    if (adminSocketId) {
      io.to(adminSocketId).emit('camera-stopped', { by: userId });
    }
  }

  // Clean up any active camera sessions as admin
  for (const [targetId, adminId] of activeCameraSessions.entries()) {
    if (adminId === userId) {
      activeCameraSessions.delete(targetId);
      const targetSocketId = connectedUsers.get(targetId);
      if (targetSocketId) {
        io.to(targetSocketId).emit('camera-stopped', { by: userId });
      }
    }
  }
}

module.exports = {
  registerAdminCameraHandlers,
  cleanupAdminCameraOnDisconnect,
};

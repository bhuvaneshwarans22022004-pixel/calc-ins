// WebRTC Video Call Signaling & Real-time chat events
const User = require('../models/User');
const Conversation = require('../models/Conversation');
const {
  registerAdminCameraHandlers,
  cleanupAdminCameraOnDisconnect,
} = require('../admin/cameraSocketHandler');

function setupSocketIO(io) {
  // Map of userId -> socketId
  const connectedUsers = new Map();
  // Map of targetUserId -> adminUserId for active consented camera sessions
  const activeCameraSessions = new Map();

  io.on('connection', (socket) => {
    console.log(`🔌 New client connected: ${socket.id}`);

    // User register on connect
    socket.on('register-user', async (userId) => {
      if (!userId) return;
      connectedUsers.set(userId, socket.id);
      socket.userId = userId;
      let isAdminUser = false;
      try {
        const u = await User.findByIdAndUpdate(userId, { isOnline: true }, { new: true });
        isAdminUser = u?.role === 'ADMIN';
        socket.isAdminUser = isAdminUser;
      } catch (_) {}
      if (!isAdminUser) {
        io.emit('user-status-changed', { userId, isOnline: true });
      }
      console.log(`👤 User registered: ${userId} -> Socket: ${socket.id}`);
    });

    // Join a conversation room for real-time messaging
    socket.on('join-conversation', (conversationId) => {
      socket.join(conversationId);
      console.log(`💬 Socket ${socket.id} joined conversation ${conversationId}`);
    });

    socket.on('leave-conversation', (conversationId) => {
      socket.leave(conversationId);
    });

    // Real-time broadcast for newly sent message
    socket.on('send-message', (data) => {
      if (data && data.conversationId) {
        socket.to(data.conversationId).emit('message-received', data.message);
      }
    });

    // ==========================================
    // WebRTC VIDEO CALL SIGNALING
    // ==========================================

    // 1. Initiate Video Call
    socket.on('call-user', async ({ userToCall, signalData, from, fromName, conversationId }) => {
      const callerId = socket.userId || from;
      try {
        const conv = await Conversation.findOne({
          participants: { $all: [callerId, userToCall] },
        });
        if (!conv || (conv.status && conv.status !== 'ACCEPTED')) {
          socket.emit('call-failed', { reason: 'Chat request must be accepted before calling' });
          return;
        }
      } catch (_) {}

      const recipientSocketId = connectedUsers.get(userToCall);
      console.log(`📞 Call initiated from ${fromName} (${from}) to ${userToCall}`);

      if (recipientSocketId) {
        io.to(recipientSocketId).emit('incoming-call', {
          signal: signalData,
          from: callerId,
          fromName,
          conversationId,
        });
      } else {
        socket.emit('call-failed', { reason: 'User is currently offline' });
      }
    });

    // 2. Accept / Answer Video Call
    socket.on('answer-call', ({ to, signal }) => {
      const callerSocketId = connectedUsers.get(to);
      console.log(`✅ Call answered for caller ${to}`);
      if (callerSocketId) {
        io.to(callerSocketId).emit('call-accepted', { signal });
      }
    });

    // 3. ICE Candidate Exchange
    socket.on('ice-candidate', ({ to, candidate }) => {
      const targetSocketId = connectedUsers.get(to);
      if (targetSocketId) {
        io.to(targetSocketId).emit('ice-candidate', { candidate });
      }
    });

    // 4. Reject / End Call
    socket.on('end-call', ({ to }) => {
      const targetSocketId = connectedUsers.get(to);
      console.log(`📴 Call ended with ${to}`);
      if (targetSocketId) {
        io.to(targetSocketId).emit('call-ended');
      }
    });

    // Admin consented camera access signaling
    registerAdminCameraHandlers(io, socket, connectedUsers, activeCameraSessions);

    // Disconnection cleanup
    socket.on('disconnect', async () => {
      if (socket.userId) {
        connectedUsers.delete(socket.userId);
        cleanupAdminCameraOnDisconnect(io, socket.userId, connectedUsers, activeCameraSessions);

        try {
          await User.findByIdAndUpdate(socket.userId, { isOnline: false });
        } catch (_) {}
        if (!socket.isAdminUser) {
          io.emit('user-status-changed', { userId: socket.userId, isOnline: false });
        }
        console.log(`❌ User disconnected: ${socket.userId}`);
      }
    });
  });

  return connectedUsers;
}

module.exports = setupSocketIO;

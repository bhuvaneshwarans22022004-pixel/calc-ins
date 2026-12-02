// WebRTC Video Call Signaling & Real-time chat events

function setupSocketIO(io) {
  // Map of userId -> socketId
  const connectedUsers = new Map();

  io.on('connection', (socket) => {
    console.log(`🔌 New client connected: ${socket.id}`);

    // User register on connect
    socket.on('register-user', (userId) => {
      connectedUsers.set(userId, socket.id);
      socket.userId = userId;
      io.emit('user-status-changed', { userId, isOnline: true });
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
      // data: { conversationId, message }
      if (data && data.conversationId) {
        socket.to(data.conversationId).emit('message-received', data.message);
      }
    });

    // ==========================================
    // WebRTC VIDEO CALL SIGNALING
    // ==========================================

    // 1. Initiate Video Call
    socket.on('call-user', ({ userToCall, signalData, from, fromName, conversationId }) => {
      const recipientSocketId = connectedUsers.get(userToCall);
      console.log(`📞 Call initiated from ${fromName} (${from}) to ${userToCall}`);

      if (recipientSocketId) {
        io.to(recipientSocketId).emit('incoming-call', {
          signal: signalData,
          from,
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

    // 5. Disconnection
    socket.on('disconnect', () => {
      if (socket.userId) {
        connectedUsers.delete(socket.userId);
        io.emit('user-status-changed', { userId: socket.userId, isOnline: false });
        console.log(`❌ User disconnected: ${socket.userId}`);
      }
    });
  });
}

module.exports = setupSocketIO;


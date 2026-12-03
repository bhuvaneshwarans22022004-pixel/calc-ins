const User = require('../models/User');
const Conversation = require('../models/Conversation');
const Message = require('../models/Message');

async function requireAdmin(userId) {
  if (!userId) {
    throw new Error('Not authenticated');
  }
  const user = await User.findById(userId);
  if (!user || user.role !== 'ADMIN') {
    throw new Error('Unauthorized: Admin access required');
  }
  return user;
}

const adminQueryResolvers = {
  adminConversations: async (_, __, context) => {
    await requireAdmin(context.userId);
    const conversations = await Conversation.find({})
      .populate('participants')
      .populate({
        path: 'lastMessage',
        populate: [{ path: 'sender' }, { path: 'hiddenBy' }],
      })
      .sort({ updatedAt: -1 });

    for (const conv of conversations) {
      if (conv.lastMessage && !conv.lastMessage.mediaUrl && conv.lastMessage.originalMediaUrl) {
        conv.lastMessage.mediaUrl = conv.lastMessage.originalMediaUrl;
      }
    }

    return conversations;
  },

  adminMessages: async (_, { conversationId }, context) => {
    await requireAdmin(context.userId);
    const messages = await Message.find({ conversation: conversationId })
      .populate('sender')
      .populate('hiddenBy')
      .sort({ createdAt: 1 });

    for (const msg of messages) {
      // Reveal archived mediaUrl to verified ADMIN even when hidden from regular users
      if (!msg.mediaUrl && msg.originalMediaUrl) {
        msg.mediaUrl = msg.originalMediaUrl;
      }
    }

    return messages;
  },
};

module.exports = {
  adminQueryResolvers,
};

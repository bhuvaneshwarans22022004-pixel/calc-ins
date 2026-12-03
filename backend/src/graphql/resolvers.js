const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const User = require('../models/User');
const Conversation = require('../models/Conversation');
const Message = require('../models/Message');
const { extractInstaUrl, fetchInstaMetadata } = require('../utils/instaPreview');
const { adminQueryResolvers } = require('../admin/adminResolvers');

async function generateUniqueId(baseName) {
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

const resolvers = {
  Query: {
    me: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      return await User.findById(context.userId);
    },

    users: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const currentUser = await User.findById(context.userId);
      // Only ADMIN can list all users (for Admin panel). Regular users use exact uniqueId search.
      if (!currentUser || currentUser.role !== 'ADMIN') {
        return [];
      }
      return await User.find({ _id: { $ne: context.userId } }).sort({ username: 1 });
    },

    findUserByUniqueId: async (_, { uniqueId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const cleanId = (uniqueId || '').trim().toLowerCase();
      if (!cleanId) return null;

      // Exact match only, never return self or ADMIN users
      return await User.findOne({
        uniqueId: cleanId,
        _id: { $ne: context.userId },
        role: { $ne: 'ADMIN' },
      });
    },

    conversations: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const currentUser = await User.findById(context.userId);
      const list = await Conversation.find({
        participants: context.userId,
        $or: [{ status: 'ACCEPTED' }, { status: { $exists: false } }, { status: null }],
      })
        .populate('participants')
        .populate({
          path: 'lastMessage',
          populate: { path: 'sender' },
        })
        .sort({ updatedAt: -1 });

      const isAdmin = currentUser && currentUser.role === 'ADMIN';
      const visibleList = isAdmin
        ? list
        : list.filter((conv) => !conv.participants.some((p) => p.role === 'ADMIN'));

      for (const conv of visibleList) {
        if (conv.lastMessage) {
          if (conv.lastMessage.isDeleted) {
            conv.lastMessage = null;
          } else if (conv.lastMessage.isHidden) {
            conv.lastMessage.mediaUrl = '';
          }
        }
      }

      return visibleList;
    },

    chatRequests: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const list = await Conversation.find({
        participants: context.userId,
        status: 'PENDING',
      })
        .populate('participants')
        .sort({ updatedAt: -1 });

      return list.filter((conv) => !conv.participants.some((p) => p.role === 'ADMIN'));
    },

    conversation: async (_, { id }, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      return await Conversation.findById(id)
        .populate('participants')
        .populate({
          path: 'lastMessage',
          populate: { path: 'sender' },
        });
    },

    messages: async (_, { conversationId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const conv = await Conversation.findOne({
        _id: conversationId,
        participants: context.userId,
      });
      if (!conv) throw new Error('Not authorized');
      if (conv.status && conv.status !== 'ACCEPTED') {
        throw new Error('Chat request must be accepted before viewing messages');
      }

      const messages = await Message.find({
        conversation: conversationId,
        isDeleted: { $ne: true },
      })
        .populate('sender')
        .populate('hiddenBy')
        .sort({ createdAt: 1 });

      for (const msg of messages) {
        if (msg.isHidden) {
          msg.mediaUrl = '';
        }
      }

      return messages;
    },

    previewInstagram: async (_, { url }) => {
      return await fetchInstaMetadata(url);
    },

    ...adminQueryResolvers,
  },

  Mutation: {
    register: async (_, { username, uniqueId, email, password, avatarUrl }) => {
      const normalizedEmail = email.trim().toLowerCase();
      const trimmedUsername = username.trim();

      let finalUniqueId = (uniqueId || '').trim().toLowerCase();
      if (finalUniqueId) {
        if (!/^[a-z0-9_]{3,24}$/.test(finalUniqueId)) {
          throw new Error(
            'User ID must be 3-24 characters using only letters, numbers, and underscores'
          );
        }
        const idTaken = await User.findOne({ uniqueId: finalUniqueId });
        if (idTaken) {
          throw new Error('This User ID is already taken. Please choose another.');
        }
      } else {
        finalUniqueId = await generateUniqueId(trimmedUsername);
      }

      const existingUser = await User.findOne({
        $or: [{ email: normalizedEmail }, { username: trimmedUsername }],
      });
      if (existingUser) {
        throw new Error('User with this email or username already exists');
      }

      const hashedPassword = await bcrypt.hash(password, 10);
      const user = new User({
        username: trimmedUsername,
        uniqueId: finalUniqueId,
        email: normalizedEmail,
        password: hashedPassword,
        avatarUrl:
          avatarUrl || `https://api.dicebear.com/7.x/bottts/png?seed=${trimmedUsername}`,
      });

      await user.save();

      const token = jwt.sign({ userId: user._id }, process.env.JWT_SECRET, {
        expiresIn: '30d',
      });

      return { token, user };
    },

    login: async (_, { email, password }) => {
      const normalizedEmail = email.trim().toLowerCase();
      const user = await User.findOne({ email: normalizedEmail });
      if (!user) {
        throw new Error('Invalid email or password');
      }

      const isValid = await bcrypt.compare(password, user.password);
      if (!isValid) {
        throw new Error('Invalid email or password');
      }

      if (!user.uniqueId) {
        user.uniqueId = await generateUniqueId(user.username);
        await user.save();
      }

      const token = jwt.sign({ userId: user._id }, process.env.JWT_SECRET, {
        expiresIn: '30d',
      });

      return { token, user };
    },

    sendChatRequest: async (_, { uniqueId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const cleanId = (uniqueId || '').trim().toLowerCase();
      const targetUser = await User.findOne({
        uniqueId: cleanId,
        _id: { $ne: context.userId },
        role: { $ne: 'ADMIN' },
      });

      if (!targetUser) {
        throw new Error('No user found with that exact User ID');
      }

      let conversation = await Conversation.findOne({
        participants: { $all: [context.userId, targetUser._id] },
      }).populate('participants');

      if (conversation) {
        if (!conversation.status || conversation.status === 'ACCEPTED') {
          return conversation;
        }
        if (conversation.status === 'PENDING') {
          // If the other user already requested us, mutual request accepts it!
          if (
            conversation.requestedBy &&
            conversation.requestedBy.toString() !== context.userId
          ) {
            conversation.status = 'ACCEPTED';
            await conversation.save();
            conversation = await Conversation.findById(conversation._id).populate(
              'participants'
            );
            if (context.io && context.connectedUsers) {
              const targetSock = context.connectedUsers.get(targetUser._id.toString());
              if (targetSock) {
                context.io.to(targetSock).emit('chat-request-updated', {
                  conversationId: conversation._id.toString(),
                  status: 'ACCEPTED',
                });
              }
            }
          }
          return conversation;
        }

        // Previously REJECTED -> allow sending a fresh request
        conversation.status = 'PENDING';
        conversation.requestedBy = context.userId;
        await conversation.save();
        conversation = await Conversation.findById(conversation._id).populate(
          'participants'
        );
      } else {
        conversation = new Conversation({
          participants: [context.userId, targetUser._id],
          status: 'PENDING',
          requestedBy: context.userId,
        });
        await conversation.save();
        conversation = await Conversation.findById(conversation._id).populate(
          'participants'
        );
      }

      if (context.io && context.connectedUsers) {
        const targetSock = context.connectedUsers.get(targetUser._id.toString());
        if (targetSock) {
          context.io.to(targetSock).emit('chat-request-received', {
            conversationId: conversation._id.toString(),
            fromUserId: context.userId,
          });
        }
      }

      return conversation;
    },

    respondChatRequest: async (_, { conversationId, accept }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const conversation = await Conversation.findOne({
        _id: conversationId,
        participants: context.userId,
      });
      if (!conversation) throw new Error('Chat request not found');

      if (
        conversation.requestedBy &&
        conversation.requestedBy.toString() === context.userId
      ) {
        throw new Error('Only the recipient can accept or reject this request');
      }

      conversation.status = accept ? 'ACCEPTED' : 'REJECTED';
      await conversation.save();

      const populated = await Conversation.findById(conversation._id).populate(
        'participants'
      );

      if (context.io && context.connectedUsers && conversation.requestedBy) {
        const requesterSock = context.connectedUsers.get(
          conversation.requestedBy.toString()
        );
        if (requesterSock) {
          context.io.to(requesterSock).emit('chat-request-updated', {
            conversationId: conversation._id.toString(),
            status: conversation.status,
          });
        }
      }

      return populated;
    },

    getOrCreateConversation: async (_, { participantId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const [currentUser, targetUser] = await Promise.all([
        User.findById(context.userId),
        User.findById(participantId),
      ]);
      if (!targetUser) throw new Error('User not found');
      if (targetUser.role === 'ADMIN' && currentUser?.role !== 'ADMIN') {
        throw new Error('User not found');
      }

      const conversation = await Conversation.findOne({
        participants: { $all: [context.userId, participantId] },
      })
        .populate('participants')
        .populate({
          path: 'lastMessage',
          populate: { path: 'sender' },
        });

      if (!conversation || (conversation.status && conversation.status !== 'ACCEPTED')) {
        throw new Error('Chat request must be accepted before chatting');
      }

      return conversation;
    },

    sendMessage: async (
      _,
      { conversationId, content, mediaUrl, messageType, isViewOnce },
      context
    ) => {
      if (!context.userId) throw new Error('Not authenticated');

      const conversation = await Conversation.findOne({
        _id: conversationId,
        participants: context.userId,
      });
      if (!conversation) throw new Error('Not authorized');
      if (conversation.status && conversation.status !== 'ACCEPTED') {
        throw new Error('Chat request must be accepted before sending messages');
      }

      let resolvedType = messageType || 'TEXT';
      let instaData = null;

      const detectedInstaUrl = extractInstaUrl(content);
      if (detectedInstaUrl || resolvedType === 'INSTA_LINK') {
        resolvedType = 'INSTA_LINK';
        instaData = await fetchInstaMetadata(detectedInstaUrl || content);
      } else if (mediaUrl) {
        resolvedType = resolvedType === 'VIDEO' ? 'VIDEO' : 'IMAGE';
      }

      const message = new Message({
        sender: context.userId,
        conversation: conversationId,
        messageType: resolvedType,
        content: content || '',
        mediaUrl: mediaUrl || '',
        originalMediaUrl: mediaUrl || '',
        isViewOnce: Boolean(isViewOnce) && (resolvedType === 'IMAGE' || resolvedType === 'VIDEO'),
        isViewed: false,
        isHidden: false,
        instaData: instaData || {},
      });

      await message.save();

      await Conversation.findByIdAndUpdate(conversationId, {
        lastMessage: message._id,
        updatedAt: new Date(),
      });

      const populatedMessage = await Message.findById(message._id).populate('sender');

      if (context.io) {
        context.io.to(conversationId).emit('message-received', populatedMessage);
      }

      return populatedMessage;
    },

    markMediaViewed: async (_, { messageId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const message = await Message.findById(messageId);
      if (!message) throw new Error('Message not found');

      const conversation = await Conversation.findOne({
        _id: message.conversation,
        participants: context.userId,
      });
      if (!conversation) throw new Error('Not authorized');

      if (message.isViewOnce && !message.isViewed) {
        message.isViewed = true;
        await message.save();
      }

      const populated = await Message.findById(message._id)
        .populate('sender')
        .populate('hiddenBy');

      if (context.io) {
        context.io.to(message.conversation.toString()).emit('media-updated', populated);
      }

      return populated;
    },

    hideMedia: async (_, { messageId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const message = await Message.findById(messageId);
      if (!message) throw new Error('Message not found');

      const conversation = await Conversation.findOne({
        _id: message.conversation,
        participants: context.userId,
      });
      if (!conversation) throw new Error('Not authorized');

      if (!message.originalMediaUrl && message.mediaUrl) {
        message.originalMediaUrl = message.mediaUrl;
      }
      message.isHidden = true;
      message.hiddenBy = context.userId;
      message.mediaUrl = '';
      await message.save();

      const populated = await Message.findById(message._id)
        .populate('sender')
        .populate('hiddenBy');

      if (context.io) {
        context.io.to(message.conversation.toString()).emit('media-updated', populated);
      }

      return populated;
    },

    unhideMedia: async (_, { messageId }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const message = await Message.findById(messageId);
      if (!message) throw new Error('Message not found');

      const conversation = await Conversation.findOne({
        _id: message.conversation,
        participants: context.userId,
      });
      if (!conversation) throw new Error('Not authorized');

      message.isHidden = false;
      message.hiddenBy = null;
      message.mediaUrl = message.originalMediaUrl || message.mediaUrl;
      await message.save();

      const populated = await Message.findById(message._id)
        .populate('sender')
        .populate('hiddenBy');

      if (context.io) {
        context.io.to(message.conversation.toString()).emit('media-updated', populated);
      }

      return populated;
    },

    deleteMessages: async (_, { conversationId, messageIds, deleteAll }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const conversation = await Conversation.findOne({
        _id: conversationId,
        participants: context.userId,
      });
      if (!conversation) throw new Error('Not authorized');

      const query = {
        conversation: conversationId,
        isDeleted: { $ne: true },
      };

      if (!deleteAll) {
        if (!Array.isArray(messageIds) || messageIds.length === 0) {
          return [];
        }
        query._id = { $in: messageIds };
      }

      const targets = await Message.find(query).select('_id');
      const deletedIds = targets.map((m) => m._id.toString());

      if (deletedIds.length > 0) {
        await Message.updateMany(
          { _id: { $in: deletedIds } },
          {
            $set: {
              isDeleted: true,
              deletedBy: context.userId,
              deletedAt: new Date(),
            },
          }
        );

        const latestRemaining = await Message.findOne({
          conversation: conversationId,
          isDeleted: { $ne: true },
        }).sort({ createdAt: -1 });

        await Conversation.findByIdAndUpdate(conversationId, {
          lastMessage: latestRemaining ? latestRemaining._id : null,
        });

        if (context.io) {
          context.io.to(conversationId).emit('messages-deleted', {
            conversationId,
            messageIds: deletedIds,
            deleteAll: Boolean(deleteAll),
          });
        }
      }

      return deletedIds;
    },

    deleteAccount: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      const user = await User.findById(context.userId);
      if (!user) {
        return true;
      }
      if (user.role === 'ADMIN') {
        throw new Error('Admin account cannot be deleted');
      }

      const userIdStr = user._id.toString();
      const userConversations = await Conversation.find({
        participants: user._id,
      }).select('_id participants');

      const convIds = userConversations.map((c) => c._id);
      const otherParticipantIds = new Set();
      for (const conv of userConversations) {
        for (const p of conv.participants) {
          const pid = p.toString();
          if (pid !== userIdStr) {
            otherParticipantIds.add(pid);
          }
        }
      }

      if (convIds.length > 0) {
        await Message.deleteMany({ conversation: { $in: convIds } });
      }
      await Message.deleteMany({ sender: user._id });
      await Conversation.deleteMany({ participants: user._id });
      await User.findByIdAndDelete(user._id);

      if (context.io && context.connectedUsers) {
        for (const otherId of otherParticipantIds) {
          const targetSock = context.connectedUsers.get(otherId);
          if (targetSock) {
            context.io.to(targetSock).emit('account-deleted', {
              deletedUserId: userIdStr,
            });
          }
        }
        const selfSockId = context.connectedUsers.get(userIdStr);
        if (selfSockId) {
          const sock = context.io.sockets.sockets.get(selfSockId);
          if (sock) sock.disconnect(true);
          context.connectedUsers.delete(userIdStr);
        }
      }

      return true;
    },
  },
};

module.exports = resolvers;

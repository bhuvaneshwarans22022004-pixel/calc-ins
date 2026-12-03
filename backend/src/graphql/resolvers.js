const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const User = require('../models/User');
const Conversation = require('../models/Conversation');
const Message = require('../models/Message');
const { extractInstaUrl, fetchInstaMetadata } = require('../utils/instaPreview');
const { adminQueryResolvers } = require('../admin/adminResolvers');

const resolvers = {
  Query: {
    me: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      return await User.findById(context.userId);
    },

    users: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const currentUser = await User.findById(context.userId);
      const filter =
        currentUser && currentUser.role === 'ADMIN'
          ? { _id: { $ne: context.userId } }
          : { _id: { $ne: context.userId }, role: { $ne: 'ADMIN' } };
      return await User.find(filter).sort({ username: 1 });
    },

    conversations: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      const currentUser = await User.findById(context.userId);
      const list = await Conversation.find({ participants: context.userId })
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
    register: async (_, { username, email, password, avatarUrl }) => {
      const existingUser = await User.findOne({ $or: [{ email }, { username }] });
      if (existingUser) {
        throw new Error('User with this email or username already exists');
      }

      const hashedPassword = await bcrypt.hash(password, 10);
      const user = new User({
        username,
        email,
        password: hashedPassword,
        avatarUrl: avatarUrl || `https://api.dicebear.com/7.x/bottts/png?seed=${username}`,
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

      const token = jwt.sign({ userId: user._id }, process.env.JWT_SECRET, {
        expiresIn: '30d',
      });

      return { token, user };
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

      let conversation = await Conversation.findOne({
        participants: { $all: [context.userId, participantId] },
      })
        .populate('participants')
        .populate({
          path: 'lastMessage',
          populate: { path: 'sender' },
        });

      if (!conversation) {
        conversation = new Conversation({
          participants: [context.userId, participantId],
        });
        await conversation.save();
        conversation = await Conversation.findById(conversation._id).populate('participants');
      }

      return conversation;
    },

    sendMessage: async (
      _,
      { conversationId, content, mediaUrl, messageType, isViewOnce },
      context
    ) => {
      if (!context.userId) throw new Error('Not authenticated');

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

        // Update conversation's lastMessage to the latest remaining non-deleted message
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
  },
};

module.exports = resolvers;

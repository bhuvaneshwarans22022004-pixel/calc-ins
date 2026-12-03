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

      if (currentUser && currentUser.role === 'ADMIN') {
        return list;
      }

      // Hide conversations involving an ADMIN user from regular users
      return list.filter(
        (conv) => !conv.participants.some((p) => p.role === 'ADMIN')
      );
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
      return await Message.find({ conversation: conversationId })
        .populate('sender')
        .sort({ createdAt: 1 });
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

      // Only mark view-once media as viewed (and scrub URL once opened)
      if (message.isViewOnce && !message.isViewed) {
        message.isViewed = true;
        await message.save();
      }

      const populated = await Message.findById(message._id).populate('sender');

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

      const populated = await Message.findById(message._id).populate('sender');

      if (context.io) {
        context.io.to(message.conversation.toString()).emit('media-updated', populated);
      }

      return populated;
    },
  },
};

module.exports = resolvers;

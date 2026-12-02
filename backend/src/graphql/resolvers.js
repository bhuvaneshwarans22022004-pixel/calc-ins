const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const User = require('../models/User');
const Conversation = require('../models/Conversation');
const Message = require('../models/Message');
const { extractInstaUrl, fetchInstaMetadata } = require('../utils/instaPreview');

const resolvers = {
  Query: {
    me: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      return await User.findById(context.userId);
    },

    users: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      // Return all users except the current user
      return await User.find({ _id: { $ne: context.userId } }).sort({ username: 1 });
    },

    conversations: async (_, __, context) => {
      if (!context.userId) throw new Error('Not authenticated');
      return await Conversation.find({ participants: context.userId })
        .populate('participants')
        .populate({
          path: 'lastMessage',
          populate: { path: 'sender' },
        })
        .sort({ updatedAt: -1 });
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

    sendMessage: async (_, { conversationId, content, mediaUrl, messageType }, context) => {
      if (!context.userId) throw new Error('Not authenticated');

      let resolvedType = messageType || 'TEXT';
      let instaData = null;

      // Auto-detect Instagram link if provided in content or flagged as INSTA_LINK
      const detectedInstaUrl = extractInstaUrl(content);
      if (detectedInstaUrl || resolvedType === 'INSTA_LINK') {
        resolvedType = 'INSTA_LINK';
        instaData = await fetchInstaMetadata(detectedInstaUrl || content);
      } else if (mediaUrl) {
        resolvedType = 'IMAGE';
      }

      const message = new Message({
        sender: context.userId,
        conversation: conversationId,
        messageType: resolvedType,
        content: content || '',
        mediaUrl: mediaUrl || '',
        instaData: instaData || {},
      });

      await message.save();

      // Update last message in conversation
      await Conversation.findByIdAndUpdate(conversationId, {
        lastMessage: message._id,
        updatedAt: new Date(),
      });

      const populatedMessage = await Message.findById(message._id).populate('sender');

      // Emit through socket.io if server instance is hooked
      if (context.io) {
        context.io.to(conversationId).emit('message-received', populatedMessage);
      }

      return populatedMessage;
    },
  },
};

module.exports = resolvers;


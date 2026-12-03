const mongoose = require('mongoose');

const messageSchema = new mongoose.Schema(
  {
    sender: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    conversation: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Conversation',
      required: true,
    },
    messageType: {
      type: String,
      enum: ['TEXT', 'IMAGE', 'VIDEO', 'INSTA_LINK'],
      default: 'TEXT',
    },
    content: {
      type: String,
      default: '',
    },
    mediaUrl: {
      type: String,
      default: '',
    },
    originalMediaUrl: {
      type: String,
      default: '',
    },
    isViewOnce: {
      type: Boolean,
      default: false,
    },
    isViewed: {
      type: Boolean,
      default: false,
    },
    isHidden: {
      type: Boolean,
      default: false,
    },
    hiddenBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      default: null,
    },
    isDeleted: {
      type: Boolean,
      default: false,
    },
    deletedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      default: null,
    },
    deletedAt: {
      type: Date,
      default: null,
    },
    instaData: {
      url: { type: String, default: '' },
      title: { type: String, default: '' },
      author: { type: String, default: '' },
      thumbnail: { type: String, default: '' },
    },
  },
  { timestamps: true }
);

module.exports = mongoose.model('Message', messageSchema);

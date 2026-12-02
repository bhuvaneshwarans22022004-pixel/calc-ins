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
      enum: ['TEXT', 'IMAGE', 'INSTA_LINK'],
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

